//
//  CoreSteps+Git.swift
//  LintStudioCoreSpecs
//
//  The steps about other branches
//

import Foundation
import Gherkin
import LintStudioCore

extension CoreSteps {
    private static let askStep = "the app asks for ..."

    static func defineGitSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("a repository on the branch {string}, where {string} holds {string}") { world, context in
            try makeRepository(branch: context.text(0), in: world)
                .commit(Data(context.text(2).utf8), to: context.text(1))
        }
        try registry.define(
            "a repository on the branch {string}, where {string} holds {string}, not stored as UTF-8"
        ) { world, context in
            guard let data = try context.text(2).data(using: .isoLatin1) else {
                throw StepFailure("The text can't be stored in one byte for each character.")
            }
            try makeRepository(branch: context.text(0), in: world)
                .commit(data, to: context.text(1))
        }
        try registry.define("its branch {string}, where {string} holds {string}") { world, context in
            let repository = SpecRepository(folder: try world.folder())
            try repository.git("checkout", "-q", "-b", context.text(0))
            try repository.commit(Data(context.text(2).utf8), to: context.text(1))
            try repository.git("checkout", "-q", "-")
        }
        try registry.define("a single commit is checked out in it, not a branch") { world, _ in
            try SpecRepository(folder: world.folder()).git("checkout", "-q", "--detach")
        }
        try registry.define("the app asks for {string} on {string}") { world, context in
            try await ask(for: context.text(0), on: context.text(1), at: world.folder().root, in: world)
        }
        try registry.define("the app asks for {string} on {string}, in the folder {string}") { world, context in
            let folder = try world.folder().url(context.text(2))
            try await ask(for: context.text(0), on: context.text(1), at: folder, in: world)
        }
        try registry.define("the app asks for the branches") { world, _ in
            let root = try world.folder().root
            world.answer = await outcome { try await GitServiceActor().listBranches(at: root) }
        }
        try registry.define("the answer is {string}") { world, context in
            let answer = try world.require(world.answer, after: askStep).value(of: "The question")
            try expectEqual(answer, [context.text(0)], what: "The answer")
        }
        try registry.define("the answer is the list:") { world, context in
            let answer = try world.require(world.answer, after: askStep).value(of: "The question")
            try expectEqual(rows: answer.map { [$0] }, context.dataTable().rows, what: "The answer")
        }
        try registry.define("the answer is the error {string}") { world, context in
            let message = try world.require(world.answer, after: askStep).message(of: "The question")
            try expectEqual(message, context.text(0), what: "The error's message")
        }
    }

    private static func makeRepository(branch: String, in world: SpecWorld) throws -> SpecRepository {
        let repository = SpecRepository(folder: try world.folder())
        try repository.git("init", "-q", "-b", branch)
        return repository
    }

    private static func ask(for path: String, on branch: String, at folder: URL, in world: SpecWorld) async {
        world.answer = await outcome {
            [try await GitServiceActor().showFile(at: folder, branch: branch, filePath: path)]
        }
    }

    private static func outcome(_ ask: () async throws -> [String]) async -> SpecWorld.Outcome<[String]> {
        do {
            return .success(try await ask())
        } catch {
            return .failure(error.localizedDescription)
        }
    }
}
