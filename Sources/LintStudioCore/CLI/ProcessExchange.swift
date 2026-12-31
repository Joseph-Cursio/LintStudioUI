//
//  ProcessExchange.swift
//  LintStudioCore
//
//  Feeds a launched process its input, collects its output and enforces the
//  timeout for CLIToolActor.
//

import Foundation

/// One run of a process: its input, its output, its exit and its timeout.
///
/// All of these go on at the same time, so it doesn't matter in which order the
/// tool reads, writes and exits. Nothing here blocks a thread: Dispatch reports
/// when a pipe is ready. Blocking calls on Swift's cooperative threads can use
/// them all up when many tools run at once, and then no timeout fires either.
///
/// The run is over when the process has exited and both output streams have
/// ended, or at the timeout. It doesn't wait for the input to be written: a tool
/// that exits without reading it has still done its work.
nonisolated final class ProcessExchange: @unchecked Sendable {
    /// How long a process has to exit after SIGTERM, before SIGKILL.
    private static let terminationGrace = DispatchTimeInterval.milliseconds(100)

    private let input: Data?
    private let inputPipe: Pipe?
    private let outputPipe = Pipe()
    private let errorPipe = Pipe()

    /// Guards every variable below: they are used on this queue only.
    private let queue = DispatchQueue(label: "LintStudioCore.ProcessExchange")
    private var channels: [DispatchIO] = []
    private var openOutputs = 2
    private var stdout = Data()
    private var stderr = Data()
    private var exitCode: Int32?
    private var didTimeout = false
    private var timer: (any DispatchSourceTimer)?
    private var waiter: CheckedContinuation<CLIToolResult, Never>?

    /// Connects `process`, which must not be running yet. With no `input` it
    /// keeps the standard input it has.
    init(process: Process, input: Data?) {
        self.input = input
        inputPipe = input.map { _ in Pipe() }
        process.standardOutput = outputPipe
        process.standardError = errorPipe
        if let inputPipe {
            process.standardInput = inputPipe
        }
        // Set before the launch, so that the exit is never missed. Not
        // `waitUntilExit()`, which can block for ever after the process is gone.
        process.terminationHandler = { [self] finished in
            let status = finished.terminationStatus
            queue.async { [self] in
                exitCode = status
                finishIfComplete()
            }
        }
    }

    /// Exchanges input and output with `process`, which has been launched, until
    /// it is done or the timeout has passed. Call this once.
    func result(of process: Process, timeoutSeconds: UInt64) async -> CLIToolResult {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                waiter = continuation
                startTimer(for: process, seconds: timeoutSeconds)
                read(outputPipe) { $0.stdout.append($1) }
                read(errorPipe) { $0.stderr.append($1) }
                writeInput()
            }
        }
    }

    // MARK: - Input and output

    private func read(_ pipe: Pipe, append: @escaping (ProcessExchange, UnsafeBufferPointer<UInt8>) -> Void) {
        let channel = openChannel(pipe.fileHandleForReading)
        channel.read(offset: 0, length: .max, queue: queue) { [self] done, data, _ in
            data?.enumerateBytes { bytes, _, _ in append(self, bytes) }
            if done {
                channel.close()
                openOutputs -= 1
                finishIfComplete()
            }
        }
    }

    private func writeInput() {
        guard let input, let inputPipe else { return }
        let handle = inputPipe.fileHandleForWriting
        // Writing to a tool that no longer reads must not end the app with SIGPIPE.
        _ = fcntl(handle.fileDescriptor, F_SETNOSIGPIPE, 1)
        let channel = openChannel(handle)
        let bytes = input.withUnsafeBytes { DispatchData(bytes: $0) }
        channel.write(offset: 0, data: bytes, queue: queue) { done, _, _ in
            // An error here means that the tool has stopped reading, which it may
            // do. Its exit code tells whether it succeeded.
            if done { channel.close() }
        }
    }

    /// A channel that closes `handle` once it is closed itself.
    private func openChannel(_ handle: FileHandle) -> DispatchIO {
        let channel = DispatchIO(type: .stream, fileDescriptor: handle.fileDescriptor, queue: queue) { _ in
            try? handle.close()
        }
        channels.append(channel)
        return channel
    }

    // MARK: - Timeout

    private func startTimer(for process: Process, seconds: UInt64) {
        let source = DispatchSource.makeTimerSource(queue: queue)
        source.setEventHandler { [self] in
            if didTimeout {
                // Another program may still hold the pipes, so their end isn't awaited.
                if process.isRunning {
                    kill(process.processIdentifier, SIGKILL)
                }
                finish()
            } else {
                didTimeout = true
                process.terminate()
                source.schedule(deadline: .now() + Self.terminationGrace)
            }
        }
        source.schedule(deadline: .now() + .seconds(Int(clamping: seconds)))
        source.activate()
        timer = source
    }

    // MARK: - End of the run

    private func finishIfComplete() {
        if exitCode != nil, openOutputs == 0 {
            finish()
        }
    }

    private func finish() {
        guard let waiter else { return }
        self.waiter = nil
        timer?.cancel()
        timer = nil
        channels.forEach { $0.close(flags: .stop) }
        channels = []
        waiter.resume(returning: CLIToolResult(
            stdout: stdout,
            stderr: stderr,
            exitCode: didTimeout ? -1 : exitCode ?? -1,
            didTimeout: didTimeout
        ))
    }
}
