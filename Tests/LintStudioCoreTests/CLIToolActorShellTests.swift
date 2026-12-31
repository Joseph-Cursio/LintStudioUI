//
//  CLIToolActorShellTests.swift
//  LintStudioCoreTests
//
//  Sends values through the real /bin/zsh and checks that the tool gets them unchanged.
//

import Foundation
@testable import LintStudioCore
import Testing

@Suite("CLIToolActor shell commands")
struct CLIToolActorShellTests {
    /// Every ASCII character except NUL, which no argument can hold: alone, first, in the middle and last.
    nonisolated private static let asciiValues = (1...127).map { Character(UnicodeScalar($0)) }.flatMap { character in
        ["\(character)", "\(character)a", "a\(character)b", "a\(character)"]
    }

    nonisolated private static let otherValues = [
        "", " ", "''", "'\"'\"'", "R&D", "$PWD", "$(pwd)", "`pwd`", "~/Sources", "=ls", "{a,b}", "/bin/*",
        "a;pwd", "a b", "a\r\nb", "\\n", "!!", "é", "日本語 🙂", "'\u{301}", "a'\u{301}$PWD", "--config=/My Project/a.yml",
    ]

    /// `/usr/bin/printf` puts this after each argument. No shell changes it, quoted or not.
    private static let end = "/END/"

    /// What `command` prints for `arguments` when the shell fallback runs it.
    private static func received(_ arguments: [String], command: String = "/usr/bin/printf") async throws -> String {
        let tool = CLIToolActor(toolName: command, searchPaths: [], allowShellFallback: true, successExitCodes: [0])
        return try await tool.run(arguments: ["%s\(end)"] + arguments).stdoutString
    }

    /// What it prints if it gets them unchanged. `Process` itself sends "é" as "e" and an accent, with or
    /// without a shell; those are equal strings.
    private static func expected(_ arguments: [String]) -> String {
        arguments.map { $0 + end }.joined()
    }

    @Test("a tool gets each value unchanged, as one argument", arguments: otherValues)
    func valueIsUnchanged(value: String) async throws {
        #expect(try await Self.received([value, "next"]) == Self.expected([value, "next"]))
    }

    @Test("a tool gets every ASCII character unchanged")
    func asciiIsUnchanged() async throws {
        #expect(try await Self.received(Self.asciiValues) == Self.expected(Self.asciiValues))
    }

    @Test("a command is found whatever its name")
    func commandNameIsUnchanged() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let command = folder.appendingPathComponent("R&D$HOME*[tool]").path
        try FileManager.default.createSymbolicLink(atPath: command, withDestinationPath: "/usr/bin/printf")
        #expect(try await Self.received(["a"], command: command) == Self.expected(["a"]))
    }

    @Test("simple values stay without quotes", arguments: [
        "swiftlint", "--reporter", "json", "/Users/me/My_App-1.2/Sources", "a:b,c", "me@home", "c++",
    ])
    func simpleValuesAreNotQuoted(value: String) {
        #expect(CLIToolActor.escapeShellArgument(value) == value)
    }
}
