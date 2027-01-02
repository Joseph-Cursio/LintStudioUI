//
//  CoreSteps+Texts.swift
//  LintStudioCoreSpecs
//
//  The steps about YAML comments and about comparing two texts
//

import Gherkin
import LintStudioCore

/// A line of a diff, as the features write it.
struct ShownDiffLine {
    /// "−", "+" or nothing.
    let mark: String
    let text: String
    /// The line with what is highlighted in brackets.
    let highlighted: String

    /// On the main actor, as the package's lines are.
    @MainActor
    static func compare(_ oldText: String, with newText: String) -> [Self] {
        UnifiedDiffEngine.computeDiff(before: oldText, after: newText).map { line in
            let spans = line.spans.map { $0.isHighlighted ? "[\($0.text)]" : $0.text }
            return Self(
                // The mark of a line that stays is a space, and a table's cells have no spaces around them.
                mark: line.prefix == " " ? "" : line.prefix,
                text: line.text,
                highlighted: spans.isEmpty ? line.text : spans.joined()
            )
        }
    }
}

extension CoreSteps {
    // MARK: - YAML

    static func defineYAMLSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the old YAML:") { world, context in
            world.oldText = try context.lines()
        }
        try registry.define("its comments are put into:") { world, context in
            let oldText = try world.require(world.oldText, after: "the old YAML:")
            let newText = try context.lines()
            world.mergedYAML = await MainActor.run {
                YAMLCommentPreserver(yamlContent: oldText).reinsertComments(into: newText)
            }
        }
        try registry.define("the result is:") { world, context in
            let result = try world.require(world.mergedYAML, after: "its comments are put into:")
            try expectEqual(result, context.lines(), what: "The result")
        }
        try registry.define("its top-level keys are, in order:") { world, context in
            let oldText = try world.require(world.oldText, after: "the old YAML:")
            let keys = await MainActor.run { YAMLCommentPreserver(yamlContent: oldText).keyOrder }
            try expectEqual(rows: keys.map { [$0] }, context.dataTable().rows, what: "The top-level keys")
        }
    }

    // MARK: - Comparing

    static func defineDiffSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("the old text:") { world, context in
            world.oldText = try context.docString().content
        }
        try registry.define("the old text is empty") { world, _ in
            world.oldText = ""
        }
        try registry.define("the new text:") { world, context in
            world.newText = try context.docString().content
        }
        try registry.define("the old text, with Windows line endings:") { world, context in
            world.oldText = try context.docString().content.replacingOccurrences(of: "\n", with: "\r\n")
        }
        try registry.define("the new text, with Windows line endings:") { world, context in
            world.newText = try context.docString().content.replacingOccurrences(of: "\n", with: "\r\n")
        }
        try registry.define("they are compared") { world, _ in
            world.diff = await ShownDiffLine.compare(
                try world.require(world.oldText, after: "the old text:"),
                with: try world.require(world.newText, after: "the new text:")
            )
        }
        try registry.define("the diff is:") { world, context in
            try expectDiff(context, in: world) { $0.text }
        }
        try registry.define("the diff is, with what is highlighted in brackets:") { world, context in
            try expectDiff(context, in: world) { $0.highlighted }
        }
    }

    private static func expectDiff(
        _ context: StepContext,
        in world: SpecWorld,
        text: (ShownDiffLine) -> String
    ) throws {
        let header = ["mark", "line"]
        let diff = try world.require(world.diff, after: "they are compared")
        try expectEqual(
            rows: diff.map { [$0.mark, text($0)] },
            context.rows(under: header),
            what: "The diff",
            header: header
        )
    }
}
