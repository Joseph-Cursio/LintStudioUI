//
//  SpecRepository.swift
//  LintStudioCoreSpecs
//
//  A git repository for one scenario
//

import Foundation
import Gherkin

/// A small git repository in a scenario's folder.
struct SpecRepository {
    let folder: SpecFolder

    /// Writes `data` to `path` and commits it.
    func commit(_ data: Data, to path: String) throws {
        try folder.write(data, to: path)
        try git("add", "--", path)
        try git("commit", "-q", "-m", "Change \(path)")
    }

    /// Runs git with settings of its own, so that nobody's own settings or hooks play a part.
    func git(_ arguments: String...) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["-C", folder.root.path] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging([
            "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "Spec",
            "GIT_AUTHOR_EMAIL": "spec@example.com",
            "GIT_COMMITTER_NAME": "Spec",
            "GIT_COMMITTER_EMAIL": "spec@example.com",
        ]) { _, new in new }
        try process.run()
        process.waitUntilExit()
        try expect(process.terminationStatus == 0, "git \(arguments.joined(separator: " ")) failed.")
    }
}
