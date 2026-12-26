//
//  SafeFileWriterSymlinkTests.swift
//  LintStudioCoreTests
//
//  Tests for saving to a symlink
//

import Foundation
@testable import LintStudioCore
import Testing

@MainActor
@Suite("SafeFileWriter through a symlink")
struct SafeFileWriterSymlinkTests {
    private let instant = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("the text goes to the file the link leads to, and the link stays", arguments: [true, false])
    func writesThroughLink(createBackup: Bool) throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        try sandbox.file("shared.yml", "old")
        let link = try sandbox.link("config.yml", to: "shared.yml")

        try SafeFileWriter.write("new", to: link, createBackup: createBackup)

        #expect(try sandbox.text("shared.yml") == "new")
        #expect(sandbox.linkTarget("config.yml") == "shared.yml")
    }

    @Test("an absolute link into another folder")
    func writesThroughAbsoluteLink() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        try sandbox.folder("shared")
        try sandbox.folder("project")
        let target = try sandbox.file("shared/base.yml", "old")
        let link = try sandbox.link("project/config.yml", to: target.path)

        try SafeFileWriter.write("new", to: link, createBackup: false)

        #expect(try sandbox.text("shared/base.yml") == "new")
        #expect(sandbox.linkTarget("project/config.yml") == target.path)
        #expect(try sandbox.paths() == ["project", "project/config.yml", "shared", "shared/base.yml"])
    }

    @Test("a link to a link, each relative to its own folder")
    func writesThroughChain() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        try sandbox.folder("shared/real")
        try sandbox.folder("project")
        try sandbox.file("shared/real/base.yml", "old")
        try sandbox.link("shared/current.yml", to: "real/base.yml")
        let link = try sandbox.link("project/config.yml", to: "../shared/current.yml")

        try SafeFileWriter.write("new", to: link, createBackup: false)

        #expect(try sandbox.text("shared/real/base.yml") == "new")
        #expect(sandbox.linkTarget("shared/current.yml") == "real/base.yml")
        #expect(sandbox.linkTarget("project/config.yml") == "../shared/current.yml")
    }

    @Test("a relative link in a folder that is itself reached through a link")
    func writesThroughLinkInLinkedFolder() throws {
        // `..` means the parent of the folder the link is really in (`real`), not of the
        // folder name the caller used, so dropping `..` from the path as text goes wrong.
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        try sandbox.folder("real/project")
        try sandbox.file("real/base.yml", "old")
        try sandbox.link("real/project/config.yml", to: "../base.yml")
        try sandbox.link("shortcut", to: "real/project")

        try SafeFileWriter.write("new", to: sandbox.url("shortcut/config.yml"), createBackup: false)

        #expect(try sandbox.text("real/base.yml") == "new")
        #expect(sandbox.linkTarget("real/project/config.yml") == "../base.yml")
        #expect(FileManager.default.fileExists(atPath: sandbox.url("base.yml").path) == false)
    }

    @Test("the backup is an ordinary file with the old text, beside the link and named after it")
    func backupHoldsOldText() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        try sandbox.folder("shared")
        try sandbox.folder("project")
        try sandbox.file("shared/base.yml", "old", mode: 0o600)
        let link = try sandbox.link("project/config.yml", to: "../shared/base.yml")

        try SafeFileWriter.write("new", to: link) { instant }

        let backup = "project/config.yml.1700000000.backup"
        #expect(sandbox.linkTarget(backup) == nil)
        #expect(try sandbox.text(backup) == "old")
        #expect(try sandbox.mode(backup) == 0o600)
        #expect(try sandbox.paths() == ["project", "project/config.yml", backup, "shared", "shared/base.yml"])
    }

    @Test("a link whose target is missing creates the target, and there is nothing to back up")
    func createsMissingTarget() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let link = try sandbox.link("config.yml", to: "shared.yml")

        try SafeFileWriter.write("new", to: link)

        #expect(try sandbox.text("shared.yml") == "new")
        #expect(sandbox.linkTarget("config.yml") == "shared.yml")
        #expect(try sandbox.paths() == ["config.yml", "shared.yml"])
    }

    @Test("a link into a missing folder fails and changes nothing")
    func missingTargetFolderFails() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let link = try sandbox.link("config.yml", to: "missing/shared.yml")

        #expect(throws: (any Error).self) {
            try SafeFileWriter.write("new", to: link)
        }

        #expect(sandbox.linkTarget("config.yml") == "missing/shared.yml")
        #expect(try sandbox.paths() == ["config.yml"])
    }

    @Test("a loop of links fails and changes nothing")
    func loopFails() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        let link = try sandbox.link("config.yml", to: "other.yml")
        try sandbox.link("other.yml", to: "config.yml")

        let error = #expect(throws: CocoaError.self) {
            try SafeFileWriter.write("new", to: link)
        }

        #expect((error?.underlying as? POSIXError)?.code == .ELOOP)
        #expect(sandbox.linkTarget("config.yml") == "other.yml")
        #expect(sandbox.linkTarget("other.yml") == "config.yml")
        #expect(try sandbox.paths() == ["config.yml", "other.yml"])
    }

    @Test("a target in a folder that can't be written to fails and leaves nothing behind")
    func readOnlyTargetFolderFails() throws {
        let sandbox = try SafeFileWriterSandbox()
        defer { sandbox.remove() }
        try sandbox.folder("shared")
        try sandbox.file("shared/base.yml", "old")
        let link = try sandbox.link("config.yml", to: "shared/base.yml")
        try sandbox.chmod("555", path: "shared")
        defer { try? sandbox.chmod("755", path: "shared") }

        #expect(throws: (any Error).self) {
            try SafeFileWriter.write("new", to: link)
        }

        #expect(try sandbox.text("shared/base.yml") == "old")
        #expect(try sandbox.paths() == ["config.yml", "shared", "shared/base.yml"], "no backup of a save that failed")
    }
}
