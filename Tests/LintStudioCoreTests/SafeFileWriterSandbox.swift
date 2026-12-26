//
//  SafeFileWriterSandbox.swift
//  LintStudioCoreTests
//
//  A temporary folder for tests of what a save does on disk
//

import Foundation
import Testing

/// A folder of its own for one test, with the few file operations the SafeFileWriter suites repeat.
struct SafeFileWriterSandbox {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SafeFileWriterSandbox-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func url(_ path: String) -> URL {
        root.appendingPathComponent(path)
    }

    @discardableResult
    func folder(_ path: String) throws -> URL {
        try FileManager.default.createDirectory(at: url(path), withIntermediateDirectories: true)
        return url(path)
    }

    @discardableResult
    func file(_ path: String, _ text: String, mode: Int = 0o644) throws -> URL {
        try text.write(to: url(path), atomically: false, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url(path).path)
        return url(path)
    }

    /// Makes a symlink holding exactly `target`, relative or absolute.
    @discardableResult
    func link(_ path: String, to target: String) throws -> URL {
        try FileManager.default.createSymbolicLink(atPath: url(path).path, withDestinationPath: target)
        return url(path)
    }

    func text(_ path: String) throws -> String {
        try String(contentsOf: url(path), encoding: .utf8)
    }

    /// What the symlink at `path` holds, or nil when there is no symlink there.
    func linkTarget(_ path: String) -> String? {
        try? FileManager.default.destinationOfSymbolicLink(atPath: url(path).path)
    }

    func mode(_ path: String) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url(path).path)[.posixPermissions] as? Int
    }

    /// Every path in the folder, at any depth, sorted.
    func paths() throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: root.path).sorted()
    }

    /// Runs `/bin/chmod`, the only simple way to set or read back an access control list.
    func chmod(_ arguments: String..., path: String) throws {
        let process = try Process.run(
            URL(fileURLWithPath: "/bin/chmod"),
            arguments: arguments + [url(path).path]
        )
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}
