//
//  SafeFileWriterExistingFileTests.swift
//  LintStudioCoreTests
//
//  Tests for what a save keeps, and refuses, when something is already at the destination
//

import Foundation
@testable import LintStudioCore
import Testing

@MainActor
@Suite("SafeFileWriter over an existing file")
struct SafeFileWriterExistingFileTests {
    @Test("the file keeps its permissions", arguments: [0o600, 0o640, 0o664, 0o755, 0o444])
    func keepsPermissions(mode: Int) throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let file = try sandbox.file("config.yml", "old", mode: mode)

        try SafeFileWriter.write("new", to: file, createBackup: false)

        #expect(try sandbox.text("config.yml") == "new")
        #expect(try sandbox.mode("config.yml") == mode)
    }

    @Test("a file reached through a link keeps its permissions")
    func keepsPermissionsThroughLink() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        try sandbox.file("shared.yml", "old", mode: 0o600)
        let link = try sandbox.link("config.yml", to: "shared.yml")

        try SafeFileWriter.write("new", to: link, createBackup: false)

        #expect(try sandbox.text("shared.yml") == "new")
        #expect(try sandbox.mode("shared.yml") == 0o600)
    }

    @Test("a new file gets the permissions any new file does")
    func newFileGetsDefaultPermissions() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        try "plain".write(to: sandbox.url("plain.yml"), atomically: false, encoding: .utf8)

        try SafeFileWriter.write("new", to: sandbox.url("config.yml"))

        #expect(try sandbox.mode("config.yml") == sandbox.mode("plain.yml"))
    }

    @Test("the file keeps its extended attributes and access control list")
    func keepsAttributesAndACL() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let file = try sandbox.file("config.yml", "old")
        #expect(setxattr(file.path, "user.note", "kept", 4, 0, 0) == 0)
        try sandbox.chmod("+a", "everyone deny execute", path: "config.yml")

        try SafeFileWriter.write("new", to: file, createBackup: false)

        #expect(getxattr(file.path, "user.note", nil, 0, 0, 0) == 4)
        // Removing an entry fails when the file doesn't have it.
        try sandbox.chmod("-a", "everyone deny execute", path: "config.yml")
    }

    @Test("a file that was in another encoding is marked with the one it now has")
    func updatesEncodingAttribute() throws {
        // Foundation records the encoding in an extended attribute, and reads by it. Keeping
        // the old one would make the new text unreadable.
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let file = sandbox.url("config.yml")
        try "old".write(to: file, atomically: false, encoding: .utf16)

        try SafeFileWriter.write("new", to: file, createBackup: false)

        var encoding = String.Encoding.ascii
        #expect(try String(contentsOf: file, usedEncoding: &encoding) == "new")
        #expect(encoding == .utf8)
    }

    @Test("a file that can't be replaced keeps its text, and no temporary file is left")
    func failedReplacementLeavesNothingBehind() throws {
        // The hard case for cleaning up: the entry that stops the file being replaced is
        // copied to the temporary file, where it would stop that being deleted too.
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let file = try sandbox.file("config.yml", "old")
        try sandbox.chmod("+a", "everyone deny delete", path: "config.yml")
        defer { try? sandbox.chmod("-N", path: "config.yml") }

        #expect(throws: CocoaError.self) {
            try SafeFileWriter.write("new", to: file, createBackup: false)
        }

        #expect(try sandbox.text("config.yml") == "old")
        #expect(try sandbox.paths() == ["config.yml"])
    }

    @Test("a folder at the destination is refused, not replaced")
    func folderIsRefused() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let folder = try sandbox.folder("config.yml")
        try sandbox.file("config.yml/inside", "kept")

        #expect(throws: CocoaError.self) {
            try SafeFileWriter.write("new", to: folder, createBackup: false)
        }

        #expect(try sandbox.paths() == ["config.yml", "config.yml/inside"])
    }

    @Test("a reader never finds the file missing while it is being replaced")
    func replacementLeavesNoGap() async throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let file = try sandbox.file("config.yml", "old")
        let path = file.path

        let reader = Task.detached {
            var missing = 0
            while Task.isCancelled == false {
                missing += access(path, F_OK) == 0 ? 0 : 1
            }
            return missing
        }
        for round in 0..<100 {
            try SafeFileWriter.write("round \(round)", to: file, createBackup: false)
        }
        reader.cancel()

        #expect(await reader.value == 0)
    }
}
