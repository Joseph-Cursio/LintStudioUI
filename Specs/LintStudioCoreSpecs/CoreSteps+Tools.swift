//
//  CoreSteps+Tools.swift
//  LintStudioCoreSpecs
//
//  The steps about running a tool
//

import Foundation
import Gherkin
import LintStudioCore

extension CoreSteps {
    /// The file that a script writes the number of its process to.
    private static let processFile = "id"
    private static let runStep = "the app runs it"

    // MARK: - The tool, and how the app runs it

    static func defineToolSetupSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("a tool with the script:") { world, context in
            try addScript(context.lines(), to: world)
        }
        try registry.define("a tool that prints each of its arguments on a line") { world, _ in
            try addScript("printf '%s\\n' \"$@\"\n", to: world)
        }
        try registry.define("the app looks for the tool {string} where it isn't") { world, context in
            world.tool.name = try context.text(0)
        }
        try registry.define("only the shell can find it") { world, _ in
            world.tool.isFoundOnlyByShell = true
        }
        try registry.define("the app lets the shell look too") { world, _ in
            world.tool.allowsShell = true
        }
        try registry.define("the app's advice is {string}") { world, context in
            world.tool.advice = try context.text(0)
        }
        try registry.define("the time limit is {int} s") { world, context in
            world.tool.timeLimit = try context.int(0)
        }
        try registry.define("the app counts the exit codes {string} as a success") { world, context in
            let codes = try context.text(0).split(separator: ", ").map { code in
                guard let number = Int32(code) else { throw StepFailure("\"\(code)\" isn't an exit code.") }
                return number
            }
            world.tool.successCodes = Set(codes)
        }
    }

    private static func addScript(_ script: String, to world: SpecWorld) throws {
        let path = world.tool.name
        try world.folder().write(Data(("#!/bin/sh\n" + script).utf8), to: path)
        try world.folder().setPermissions(of: path, to: "755")
        world.tool.script = try world.folder().url(path)
    }

    // MARK: - Running it, and what came of it

    static func defineToolRunSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define(runStep) { world, _ in
            let start = ContinuousClock.now
            world.run = try await world.tool.run()
            world.runDuration = .now - start
        }
        try registry.define("the app runs it with the arguments:") { world, context in
            world.run = try await world.tool.run(arguments: context.dataTable().singleColumn())
        }
        try registry.define("the app runs it with {int} lines of input") { world, context in
            let input = Data((1...(try context.int(0))).map { "let value\($0) = \($0)\n" }.joined().utf8)
            world.toolInput = input
            world.run = try await world.tool.run(input: input)
        }
        try registry.define("the app runs it in the folder {string}") { world, context in
            world.run = try await world.tool.run(folder: world.folder().url(context.text(0)))
        }
        try registry.define("the app runs it, and at once cancels the task that waits for it") { world, _ in
            world.run = try await world.tool.run(isCancelled: true)
        }
        try defineToolResultSteps(in: &registry)
    }

    private static func defineToolResultSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the run succeeds with exit code {int}") { world, context in
            try expectEqual(Int(result(in: world).exitCode), context.int(0), what: "The exit code")
        }
        try registry.define("the result is a success") { world, _ in
            _ = try result(in: world)
        }
        try registry.define("the result is a failure") { world, _ in
            _ = try world.require(world.run, after: runStep).message(of: "The run")
        }
        try registry.define("the run fails with {string}") { world, context in
            let message = try world.require(world.run, after: runStep).message(of: "The run")
            try expectEqual(message, context.text(0), what: "The error's message")
        }
        try registry.define("the run took less than {int} s") { world, context in
            let duration = try world.require(world.runDuration, after: runStep)
            try expect(duration < .seconds(context.int(0)), "The run took \(duration).")
        }
        try registry.define("it gives the output:") { world, context in
            try expectEqual(result(in: world).stdoutString, context.lines(), what: "The output")
        }
        try registry.define("it gives the error output:") { world, context in
            try expectEqual(result(in: world).stderrString, context.lines(), what: "The error output")
        }
        try registry.define("its output is its input") { world, _ in
            let input = try world.require(world.toolInput, after: "\(runStep) with ... lines of input")
            let output = try result(in: world).stdout
            try expect(output == input, "\(input.count) bytes went in, and other ones came out: \(output.count).")
        }
        try registry.define("the tool is no longer running") { world, _ in
            let text = try world.folder().text(of: processFile).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let process = Int32(text) else { throw StepFailure("\"\(text)\" isn't the number of a process.") }
            // The system may take a moment. By itself the tool would run for a minute.
            for _ in 0..<100 where kill(process, 0) == 0 {
                try await Task.sleep(for: .milliseconds(100))
            }
            try expect(kill(process, 0) != 0, "The tool is still running.")
        }
    }

    private static func result(in world: SpecWorld) throws -> CLIToolResult {
        try world.require(world.run, after: runStep).value(of: "The run")
    }
}
