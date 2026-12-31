//
//  ToolRunDeadline.swift
//  LintStudioCoreTests
//
//  Lets a test fail, and not hang, when a run of a tool never ends.
//

import Foundation

/// Waits for an operation, but no longer than a limit.
///
/// `.timeLimit` can't do this: it cancels the test's task, which doesn't end a run that is stuck
/// in a blocking call. If such calls use up all of Swift's cooperative threads, no test can go on or
/// report a failure, so then the test process is stopped.
nonisolated enum ToolRunDeadline {
    /// The operation was still running at the limit.
    struct StillRunning: Error {}

    /// The operation's value or error, or `StillRunning` after `limit` seconds.
    static func run<Value: Sendable>(
        limit: Int = 60,
        _ operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let (outcomes, continuation) = AsyncStream<Result<Value, any Error>>.makeStream()
        let task = Task.detached {
            do {
                continuation.yield(.success(try await operation()))
            } catch {
                continuation.yield(.failure(error))
            }
        }
        // Not a global queue: that gets no thread either while Swift's threads are blocked.
        let timers = DispatchQueue(label: "ToolRunDeadline")
        timers.asyncAfter(deadline: .now() + .seconds(limit)) {
            continuation.yield(.failure(StillRunning()))
        }
        let abort = DispatchWorkItem { fatalError("Runs of a tool are stuck and block all of Swift's threads") }
        defer { abort.cancel() }
        timers.asyncAfter(deadline: .now() + .seconds(limit + 20), execute: abort)
        // A cancelled test leaves the loop without a value.
        for await outcome in outcomes { return try outcome.get() }
        task.cancel()
        throw CancellationError()
    }
}
