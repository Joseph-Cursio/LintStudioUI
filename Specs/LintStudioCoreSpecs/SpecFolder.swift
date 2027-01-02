//
//  SpecFolder.swift
//  LintStudioCoreSpecs
//
//  The folder that one scenario works in
//

import Foundation
import Gherkin

/// A temporary folder of one scenario's own. It goes when the scenario is over, with everything in it.
final class SpecFolder {
    let root: URL
    /// What makes the folder deletable again, after a step has locked a part of it.
    private var unlocks: [() -> Void] = []

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("LintStudioCoreSpecs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        unlocks.forEach { $0() }
        try? FileManager.default.removeItem(at: root)
    }

    /// The place of `path`, which has to lie in the folder.
    func url(_ path: String) throws -> URL {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        try expect(
            !parts.contains("..") && !parts.contains(""),
            "\"\(path)\" isn't a path in the scenario's folder."
        )
        return root.appendingPathComponent(path)
    }

    /// Writes `data` to `path`, and makes the folders above it.
    func write(_ data: Data, to path: String) throws {
        let file = try url(path)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try data.write(to: file)
    }

    func link(_ path: String, to target: String) throws {
        _ = try url(target)
        try FileManager.default.createSymbolicLink(atPath: url(path).path, withDestinationPath: target)
    }

    func text(of path: String) throws -> String {
        try String(contentsOf: url(path), encoding: .utf8)
    }

    // MARK: - Permissions and locks

    /// The permissions of `path` as `chmod` takes them, such as "644".
    func permissions(of path: String) throws -> String {
        let attributes = try FileManager.default.attributesOfItem(atPath: url(path).path)
        guard let mode = attributes[.posixPermissions] as? Int else {
            throw StepFailure("\"\(path)\" has no permissions.")
        }
        return String(mode, radix: 8)
    }

    func setPermissions(of path: String, to permissions: String) throws {
        guard let mode = Int(permissions, radix: 8) else {
            throw StepFailure("\"\(permissions)\" aren't permissions as chmod takes them.")
        }
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url(path).path)
    }

    func closeFolder(_ path: String) throws {
        let folder = try url(path)
        try setPermissions(of: path, to: "555")
        unlocks.append {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path)
        }
    }

    /// Locks a file as Finder does. A copy of it is locked too, so all files are unlocked in the end.
    func lock(_ path: String) throws {
        let folder = root
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: url(path).path)
        unlocks.append {
            for copy in (try? FileManager.default.subpathsOfDirectory(atPath: folder.path)) ?? [] {
                try? FileManager.default.setAttributes(
                    [.immutable: false],
                    ofItemAtPath: folder.appendingPathComponent(copy).path
                )
            }
        }
    }

    // MARK: - Everything in it

    /// Every file, folder and link at any depth, sorted by name, with what it holds.
    func contents() throws -> [[String]] {
        try FileManager.default.subpathsOfDirectory(atPath: root.path).sorted().map { path in
            let file = root.appendingPathComponent(path).path
            if let target = try? FileManager.default.destinationOfSymbolicLink(atPath: file) {
                return [path, "a link to \(target)"]
            }
            var isFolder: ObjCBool = false
            if FileManager.default.fileExists(atPath: file, isDirectory: &isFolder), isFolder.boolValue {
                return [path, "a folder"]
            }
            return [path, try text(of: path)]
        }
    }
}
