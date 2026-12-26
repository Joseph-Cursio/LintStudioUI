//
//  SafeFileWriter.swift
//  LintStudioCore
//
//  Atomic file writing with optional timestamped backups
//

import Foundation

/// Writes files atomically via a temp file + rename, with optional backup.
public enum SafeFileWriter {
    /// Writes content to a file atomically, optionally creating a timestamped backup first.
    ///
    /// The content goes to a UUID-named temp file in the same directory, which then takes the
    /// destination's place in one step (`rename(2)`). A crash leaves the old file or the new
    /// one, never a partial file and never none. A write that throws leaves the destination as
    /// it was and no temp file.
    ///
    /// **Symlinks are followed.** When `destination` is a symlink, the file it leads to is
    /// written, through any further links, and the link itself stays. Everything else that
    /// uses that file sees the new content. A link whose target doesn't exist creates the
    /// target, provided its directory exists. Links that form a loop throw.
    ///
    /// An existing file keeps its permissions, access control list and, where the system
    /// allows, extended attributes. A hard link is not kept: the other names go on holding the
    /// old content.
    ///
    /// - Parameters:
    ///   - content: The string content to write.
    ///   - destination: The file URL to write to.
    ///   - createBackup: If true and the destination already exists, a timestamped
    ///     `.backup` copy is created before overwriting. For a symlink, the backup is an
    ///     ordinary file with the old content of the file the link leads to. It is still
    ///     placed beside `destination` and named after it, not beside that file.
    ///   - now: The clock that names the backup. Defaults to the system clock, so no existing
    ///     call site changes. The instant is *observable* — it goes into the backup's filename,
    ///     and `backupName(for:at:)` is what a test can assert on — so this is the one piece of
    ///     nondeterminism here worth injecting. The temp file's `UUID()` is not: nothing reads
    ///     that name, it exists only so two concurrent writes do not collide, and injecting it
    ///     would buy indirection and no testability.
    /// - Throws: File system errors from following links, or from the copy, write, or rename.
    nonisolated public static func write(
        _ content: String,
        to destination: URL,
        createBackup: Bool = true,
        // The seam itself, and the one place in this type that reads a clock — that is what a
        // default is for.
        now: @Sendable () -> Date = { Date() }
    ) throws {
        let fileManager = FileManager.default
        let target = try followingSymlinks(from: destination)
        let targetExists = fileManager.fileExists(atPath: target.path)

        // Deliberately not injected. This name exists so two concurrent writes do not collide
        // and is gone by the end of the call — nothing reads it, no test asserts on it, and a
        // provider here would buy indirection and no testability. Contrast the backup name
        // below, which survives the call and is therefore worth controlling.
        // swiftprojectlint:disable:next non-injected-nondeterminism
        let tempName = "\(target.lastPathComponent).\(UUID().uuidString).tmp"
        // Beside the target rather than the link: a rename can't cross volumes.
        let tempURL = target
            .deletingLastPathComponent()
            .appendingPathComponent(tempName)

        // Does nothing after a successful rename, when the temp file is gone.
        defer { removeTempFile(at: tempURL) }

        try Data().write(to: tempURL, options: .withoutOverwriting)
        if targetExists {
            // Private until it holds the target's own permissions, so the content of a file
            // only its owner may read is never readable by others.
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: tempURL.path)

            // Before the content, because writing that updates the attribute that names its
            // encoding. The result is ignored because some attributes can't be set by every
            // process, and losing a Finder tag is no reason to refuse a save.
            _ = copyfile(target.path, tempURL.path, nil, copyfile_flags_t(COPYFILE_XATTR))
        }
        try content.write(to: tempURL, atomically: false, encoding: .utf8)
        // Flushed before the rename, so a power cut isn't likely to keep the rename and lose
        // the content.
        let handle = try FileHandle(forWritingTo: tempURL)
        try handle.synchronize()
        try handle.close()
        if targetExists {
            // After the content, because it may make the temp file read-only.
            try copyPermissions(from: target, to: tempURL)
        }

        // Taken only once the temp file is ready, so a write that fails before then doesn't
        // add a backup.
        if createBackup, targetExists {
            let backupURL = destination
                .deletingLastPathComponent()
                .appendingPathComponent(backupName(for: destination, at: now()))

            if fileManager.fileExists(atPath: backupURL.path) {
                try fileManager.removeItem(at: backupURL)
            }
            try fileManager.copyItem(at: target, to: backupURL)
        }

        // Not `FileManager.replaceItemAt`: it refuses a read-only file, and it replaces a
        // directory, contents and all, with the new file.
        guard rename(tempURL.path, target.path) == 0 else {
            throw writeError(errno, at: target)
        }
    }

    /// The name a backup of `destination` taken at `instant` is given.
    ///
    /// Lifted out of `write` so the naming can be asserted on directly. It also states the
    /// collision rule that was previously only visible by reading the surrounding code: the
    /// stamp has one-second resolution, so two writes inside the same second name the same
    /// backup, and the second overwrites the first.
    nonisolated public static func backupName(for destination: URL, at instant: Date) -> String {
        "\(destination.lastPathComponent).\(Int(instant.timeIntervalSince1970)).backup"
    }

    /// The file `url` leads to: `url` itself unless it is a symlink. The file need not exist.
    ///
    /// Followed by hand because `realpath(3)` fails when the last file is missing. Each `..` in
    /// a link is left in the path for the system to resolve. Dropping it as text would give
    /// the wrong directory when the directory before it is itself a symlink.
    nonisolated private static func followingSymlinks(from url: URL) throws -> URL {
        var current = url
        // The system's own limit on links in one path, plus a last look at where they end.
        for _ in 0...MAXSYMLINKS {
            guard let next = try? FileManager.default.destinationOfSymbolicLink(atPath: current.path) else {
                return current
            }
            current = next.hasPrefix("/")
                ? URL(fileURLWithPath: next)
                : current.deletingLastPathComponent().appendingPathComponent(next)
        }
        throw writeError(ELOOP, at: url)
    }

    /// Gives `tempURL` the permissions and access control list of `original`.
    nonisolated private static func copyPermissions(from original: URL, to tempURL: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: original.path)
        if let permissions = attributes[.posixPermissions] {
            try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: tempURL.path)
        }
        guard copyfile(original.path, tempURL.path, nil, copyfile_flags_t(COPYFILE_ACL)) == 0 else {
            throw writeError(errno, at: original)
        }
    }

    /// Deletes the temp file if it is still there.
    nonisolated private static func removeTempFile(at url: URL) {
        // An access control list copied from the target may forbid deleting the file.
        if let emptyList = acl_init(0) {
            acl_set_file(url.path, ACL_TYPE_EXTENDED, emptyList)
            acl_free(UnsafeMutableRawPointer(emptyList))
        }
        try? FileManager.default.removeItem(at: url)
    }

    /// "The file … couldn’t be saved", with the system's reason underneath.
    nonisolated private static func writeError(_ code: Int32, at url: URL) -> CocoaError {
        CocoaError(.fileWriteUnknown, userInfo: [
            NSFilePathErrorKey: url.path,
            NSUnderlyingErrorKey: POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO),
        ])
    }
}
