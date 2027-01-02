//
//  ToolSetup.swift
//  LintStudioCoreSpecs
//
//  The tool that a scenario runs, and how the app runs it
//

import Foundation
import Gherkin
import LintStudioCore

/// What the Given steps say about the tool and the app, and one run of it.
struct ToolSetup {
    /// Seconds that a run may take in a scenario that is not about the time limit. Less than `patience`.
    private static let usualTimeLimit = 40
    /// Seconds after which a run counts as one that never ends, so that the scenario fails and doesn't hang.
    private static let patience = 60

    /// The name that the app knows the tool by.
    var name = "checker"
    /// Where the script is, if the scenario has one.
    var script: URL?
    var isFoundOnlyByShell = false
    var allowsShell = false
    var advice: String?
    var timeLimit = usualTimeLimit
    /// Nil leaves it to the package.
    var successCodes: Set<Int32>?

    /// The tool as the app sets it up.
    private func actor() -> CLIToolActor {
        // A script that only the shell may find is called by its path, because PATH is the same for all scenarios.
        let toolName = isFoundOnlyByShell ? script?.path ?? name : name
        let searchPaths = isFoundOnlyByShell ? [] : [script?.path ?? "/nowhere/\(name)"]
        guard let successCodes else {
            return CLIToolActor(
                toolName: toolName,
                searchPaths: searchPaths,
                installMessage: advice,
                timeoutSeconds: UInt64(timeLimit),
                allowShellFallback: allowsShell || isFoundOnlyByShell
            )
        }
        return CLIToolActor(
            toolName: toolName,
            searchPaths: searchPaths,
            installMessage: advice,
            timeoutSeconds: UInt64(timeLimit),
            allowShellFallback: allowsShell || isFoundOnlyByShell,
            successExitCodes: successCodes
        )
    }

    /// Runs the tool, and gives up on a run that never ends.
    func run(
        arguments: [String] = [],
        input: Data? = nil,
        folder: URL? = nil,
        isCancelled: Bool = false
    ) async throws -> SpecWorld.Outcome<CLIToolResult> {
        let tool = actor()
        let (outcomes, continuation) = AsyncStream<Result<CLIToolResult, any Error>?>.makeStream()
        let run = Task.detached {
            do {
                let result = try await tool.run(arguments: arguments, stdin: input, workingDirectory: folder)
                continuation.yield(.success(result))
            } catch {
                continuation.yield(.failure(error))
            }
        }
        if isCancelled { run.cancel() }
        // Not a task: if runs block all of Swift's threads, no task goes on.
        let clock = DispatchQueue(label: "LintStudioCoreSpecs.ToolSetup")
        clock.asyncAfter(deadline: .now() + .seconds(Self.patience)) { continuation.yield(nil) }

        for await outcome in outcomes {
            switch outcome {
            case .success(let result): return .success(result)
            case .failure(let error): return .failure(error.localizedDescription)
            case nil: throw StepFailure("The run hadn't ended after \(Self.patience) seconds.")
            }
        }
        throw CancellationError()
    }
}
