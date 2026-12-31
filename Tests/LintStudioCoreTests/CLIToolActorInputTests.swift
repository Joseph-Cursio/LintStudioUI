//
//  CLIToolActorInputTests.swift
//  LintStudioCoreTests
//
//  Runs real programs with more input than a pipe holds (64 KB), and programs that leave their
//  input or output in an unusual state. Each run must end, with the whole output or by timeout.
//

import Foundation
@testable import LintStudioCore
import Testing

@Suite("CLIToolActor input and output")
struct CLIToolActorInputTests {
    /// Far more than the pipes to and from a tool hold together.
    private static let longInput = Data(String(repeating: "let value = 1\n", count: 80_000).utf8)

    private static func tool(_ path: String, timeoutSeconds: UInt64 = 40) -> CLIToolActor {
        CLIToolActor(
            toolName: path,
            searchPaths: [path],
            timeoutSeconds: timeoutSeconds,
            successExitCodes: [0]
        )
    }

    /// Runs a script with `/bin/sh`, which gets `stdin` as its input and `name` as its `$0`.
    private static func runScript(
        _ script: String,
        stdin: Data?,
        name: String = "script",
        timeoutSeconds: UInt64 = 40
    ) async throws -> CLIToolResult {
        let shell = tool("/bin/sh", timeoutSeconds: timeoutSeconds)
        return try await ToolRunDeadline.run {
            try await shell.run(arguments: ["-c", script, name], stdin: stdin)
        }
    }

    nonisolated private static func isTimeout(_ error: any Error) -> Bool {
        if case CLIToolError.timedOut = error { true } else { false }
    }

    // MARK: - Tools that read their input

    @Test("a tool gets the whole input and its whole output comes back", arguments: [0, 1, 65_536, 65_537, 5_000_000])
    func inputOfAnySize(byteCount: Int) async throws {
        let input = Data((0..<byteCount).map { UInt8(truncatingIfNeeded: $0 &* 31) })
        let cat = Self.tool("/bin/cat")
        let result = try await ToolRunDeadline.run { try await cat.run(arguments: [], stdin: input) }
        #expect(result.stdout == input)
    }

    @Test("a tool may write a lot before it reads its input")
    func outputBeforeInput() async throws {
        let result = try await Self.runScript("seq 1 100000; seq 1 100000 >&2; wc -c", stdin: Self.longInput)
        let lines = result.stdoutString.split(separator: "\n")
        #expect(lines.count == 100_001)
        #expect(lines.last?.trimmingCharacters(in: .whitespaces) == "\(Self.longInput.count)")
        #expect(result.stderrString.split(separator: "\n").count == 100_000)
    }

    @Test("many runs with long input all end")
    func manyRunsWithLongInput() async throws {
        let input = Self.longInput
        let outputs = try await ToolRunDeadline.run {
            try await withThrowingTaskGroup(of: Data.self) { group in
                for _ in 0..<32 {
                    group.addTask { try await Self.tool("/bin/cat").run(arguments: [], stdin: input).stdout }
                }
                return try await group.reduce(into: []) { $0.append($1) }
            }
        }
        #expect(outputs.count == 32)
        #expect(outputs.allSatisfy { $0 == input })
    }

    // MARK: - Tools that don't read their input

    @Test("a tool may end without reading its input", arguments: [
        "echo answer",
        "head -c 10 >/dev/null; echo answer",
        "exec 0<&-; sleep 1; echo answer",
    ])
    func inputLeftUnread(script: String) async throws {
        let result = try await Self.runScript(script, stdin: Self.longInput)
        #expect(result.stdoutString == "answer\n")
    }

    @Test("the exit code decides when a tool ends without reading its input")
    func failureWithInputLeftUnread() async throws {
        do {
            _ = try await Self.runScript("echo 'bad option' >&2; exit 64", stdin: Self.longInput)
            Issue.record("Expected .executionFailed")
        } catch CLIToolError.executionFailed(let message) {
            #expect(message.contains("bad option"))
        }
    }

    @Test("a tool that never reads its input is stopped at the timeout")
    func timeoutWithInputLeftUnread() async throws {
        await #expect { try await Self.runScript("exec sleep 90", stdin: Self.longInput, timeoutSeconds: 1) }
            throws: { Self.isTimeout($0) }
    }

    // MARK: - Programs started by the tool

    /// A part of a script that runs until the file `$0` is gone, or for 90 seconds.
    private static let leftover = "(for second in $(seq 90); do [ -e \"$0\" ] || exit; sleep 1; done)"

    /// Calls `body` with a file that is there until `body` returns.
    private static func withMarkerFile(_ body: (String) async throws -> Void) async throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: marker)
        defer { try? FileManager.default.removeItem(at: marker) }
        try await body(marker.path)
    }

    /// The timeout's SIGTERM reaches the programs that the tool started too, unless they ignore it.
    @Test("a program that a stopped tool leaves behind doesn't keep the run waiting")
    func leftoverProgramHoldsOutput() async throws {
        try await Self.withMarkerFile { marker in
            let script = "trap '' TERM; \(Self.leftover) & trap - TERM; wait"
            await #expect { try await Self.runScript(script, stdin: nil, name: marker, timeoutSeconds: 1) }
                throws: { Self.isTimeout($0) }
        }
    }

    /// Each script writes the id of a process to the file `$0`. The first one can only be ended by
    /// SIGKILL. The second one's program is only ended by the SIGTERM, which reaches it too.
    @Test("the timeout ends the tool and the programs it started", arguments: [
        "trap '' TERM; echo $$ >\"$0\"; for second in $(seq 90); do sleep 1; done",
        "sleep 90 & echo $! >\"$0\"; wait",
    ])
    func timeoutEndsProcesses(script: String) async throws {
        try await Self.withMarkerFile { marker in
            await #expect { try await Self.runScript(script, stdin: Self.longInput, name: marker, timeoutSeconds: 5) }
                throws: { Self.isTimeout($0) }
            let text = try String(contentsOfFile: marker, encoding: .utf8)
            let process = try #require(Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)))
            // Less than the 90 seconds after which the process ends by itself.
            for _ in 0..<300 where kill(process, 0) == 0 {
                try await Task.sleep(for: .milliseconds(100))
            }
            #expect(kill(process, 0) == -1)
        }
    }

    @Test("a program that holds only the tool's input doesn't keep the run waiting")
    func leftoverProgramHoldsInput() async throws {
        try await Self.withMarkerFile { marker in
            let script = "exec 3<&0; \(Self.leftover) <&3 >/dev/null 2>&1 & echo answer"
            let result = try await Self.runScript(script, stdin: Self.longInput, name: marker)
            #expect(result.stdoutString == "answer\n")
        }
    }

    // MARK: - Failed launches

    /// Other tests open pipes at the same time, so the limit lies far above what they use and far
    /// below the six descriptors per launch that the pipes of a run take.
    @Test("failed launches leave no pipes open")
    func failedLaunchesCloseTheirPipes() async throws {
        let launches = 200
        let tool = Self.tool("/etc/hosts")
        let openBefore = Self.openDescriptorCount()
        for _ in 0..<launches {
            await #expect(throws: CLIToolError.self) { try await tool.run(arguments: [], stdin: Data()) }
        }
        #expect(Self.openDescriptorCount() - openBefore < launches * 3)
    }

    private static func openDescriptorCount() -> Int {
        (0..<getdtablesize()).count { fcntl($0, F_GETFD) != -1 }
    }

    // MARK: - Threads and cancellation

    @Test("the timeout ends every one of many runs")
    func manyRunsTimeOut() async throws {
        let timeouts = try await ToolRunDeadline.run {
            await withTaskGroup(of: Bool.self) { group in
                for _ in 0..<48 {
                    group.addTask {
                        do {
                            _ = try await Self.tool("/bin/sleep", timeoutSeconds: 1).run(arguments: ["90"])
                            return false
                        } catch {
                            return Self.isTimeout(error)
                        }
                    }
                }
                return await group.reduce(into: 0) { $0 += $1 ? 1 : 0 }
            }
        }
        #expect(timeouts == 48)
    }

    @Test("a run whose caller is cancelled still ends with the whole output")
    func cancelledCaller() async throws {
        let input = Self.longInput
        let result = try await ToolRunDeadline.run {
            let run = Task { try await Self.tool("/bin/cat").run(arguments: [], stdin: input) }
            run.cancel()
            return try await run.value
        }
        #expect(result.stdout == input)
    }
}
