//
//  CoreSteps+Files.swift
//  LintStudioCoreSpecs
//
//  The steps about files, and about saving them
//

import Foundation
import Gherkin
import LintStudioCore

extension CoreSteps {
    /// The time of a save whose step doesn't name one, so that a backup's name is known.
    private static let usualSecond = 1_000

    // MARK: - Files

    static func defineFileSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("an empty folder") { world, _ in
            try expect(world.folder().contents().isEmpty, "The folder has files already.")
        }
        try registry.define("the file {string} with the text {string}") { world, context in
            try world.folder().write(Data(context.text(1).utf8), to: context.text(0))
        }
        try registry.define("{string} is a link to {string}") { world, context in
            try world.folder().link(context.text(0), to: context.text(1))
        }
        try registry.define("the permissions of {string} are {word}") { world, context in
            try world.folder().setPermissions(of: context.text(0), to: context.text(1))
        }
        try registry.define("the folder {string} can't be written to") { world, context in
            try world.folder().closeFolder(context.text(0))
        }
        try registry.define("the file {string} is locked") { world, context in
            try world.folder().lock(context.text(0))
        }
        try registry.define("the folder has:") { world, context in
            let header = ["name", "holds"]
            try expectEqual(
                rows: world.folder().contents(),
                context.rows(under: header),
                what: "What the folder has",
                header: header
            )
        }
        try registry.define("the folder has nothing in it") { world, _ in
            try expectEqual(rows: world.folder().contents(), [], what: "What the folder has")
        }
        try registry.define("{string} holds {string}") { world, context in
            let path = try context.text(0)
            try expectEqual(world.folder().text(of: path), context.text(1), what: "The text of \(path)")
        }
        try registry.define("the permissions of {string} are still {word}") { world, context in
            let path = try context.text(0)
            try expectEqual(
                world.folder().permissions(of: path),
                context.text(1),
                what: "The permissions of \(path)"
            )
        }
    }

    // MARK: - Saving

    static func defineSavingSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("{string} is saved to {string}") { world, context in
            try save(context.text(0), to: context.text(1), in: world)
        }
        try registry.define("{string} is saved to {string} at {int}") { world, context in
            try save(context.text(0), to: context.text(1), in: world, second: context.int(2))
            _ = try world.save?.value(of: "The save at \(context.int(2))")
        }
        try registry.define("{string} is saved to {string} without a backup") { world, context in
            try save(context.text(0), to: context.text(1), in: world, createBackup: false)
        }
        try registry.define("the save succeeds") { world, _ in
            try world.require(world.save, after: "... is saved to ...").value(of: "The save")
        }
        try registry.define("the save fails") { world, _ in
            _ = try world.require(world.save, after: "... is saved to ...").message(of: "The save")
        }
        try registry.define("the save fails, and its message names the file {string}") { world, context in
            let message = try world.require(world.save, after: "... is saved to ...").message(of: "The save")
            let shown = message.replacing(/[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}/, with: "(random)")
            let name = try context.text(0)
            try expect(shown.contains("“\(name)”"), "The message doesn't name “\(name)”: \(message)")
        }
        try registry.define("a file of {int} lines") { world, context in
            try world.folder().write(Data(longText(round: 0, lineCount: context.int(0)).utf8), to: longFile)
        }
        try registry.define(
            "another program keeps reading it while it is saved {int} times, each time with {int} other lines"
        ) { world, context in
            world.damagedReads = try await damagedReads(
                of: world.folder().url(longFile),
                saves: context.int(0),
                lineCount: context.int(1)
            )
        }
        try registry.define("that program always found a whole text") { world, _ in
            let damaged = try world.require(world.damagedReads, after: "another program keeps reading it ...")
            try expect(damaged.isEmpty, "\(damaged.count) reads went wrong. The first found \(damaged.first ?? "").")
        }
    }

    private static func save(
        _ text: String,
        to path: String,
        in world: SpecWorld,
        second: Int = usualSecond,
        createBackup: Bool = true
    ) throws {
        let file = try world.folder().url(path)
        do {
            try SafeFileWriter.write(text, to: file, createBackup: createBackup) {
                Date(timeIntervalSince1970: TimeInterval(second))
            }
            world.save = .success(())
        } catch {
            world.save = .failure(error.localizedDescription)
        }
    }

    // MARK: - A reader beside the saves

    private static let longFile = "settings.yml"

    /// A text whose every line names its round, so that a mixture of two texts shows.
    private static func longText(round: Int, lineCount: Int) -> String {
        String(repeating: "round \(round)\n", count: lineCount)
    }

    /// Reads `file` over and over while it is saved `saves` times, and says what was wrong with each bad read.
    private static func damagedReads(of file: URL, saves: Int, lineCount: Int) async throws -> [String] {
        let reader = Task.detached {
            var damaged: [String] = []
            var reads = 0
            while !Task.isCancelled {
                reads += 1
                guard let data = try? Data(contentsOf: file) else {
                    damaged.append("no file")
                    continue
                }
                let lines = String(bytes: data, encoding: .utf8)?.split(separator: "\n") ?? []
                if lines.count != lineCount || Set(lines).count != 1 {
                    damaged.append("\(lines.count) lines, of \(Set(lines).count) kinds")
                }
            }
            // Otherwise a reader that got no time to read would have found nothing wrong.
            return reads > 1 ? damaged : ["nothing, as it had no time to read"]
        }
        defer { reader.cancel() }
        for round in 1...saves {
            try SafeFileWriter.write(longText(round: round, lineCount: lineCount), to: file, createBackup: false)
        }
        reader.cancel()
        return await reader.value
    }
}
