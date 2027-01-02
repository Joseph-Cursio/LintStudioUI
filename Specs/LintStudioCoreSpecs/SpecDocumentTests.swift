//
//  SpecDocumentTests.swift
//  LintStudioCoreSpecs
//
//  Checks that Specs/README.md and Specs/STEPS.md say what the features say
//

import Foundation
import GherkinTesting
import Testing

@Suite("Specs: the documents beside the features")
struct SpecDocumentTests {
    private static let specs = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private static func lines(of document: String) throws -> [String] {
        try String(contentsOf: specs.appendingPathComponent(document), encoding: .utf8).components(separatedBy: "\n")
    }

    /// The files under Specs/Features that `line` links to.
    private static func featureLinks(in line: String) -> [String] {
        line.components(separatedBy: "](")
            .dropFirst()
            .map { String($0.prefix { !")#".contains($0) }) }
            .filter { $0.hasPrefix("Features/") }
    }

    /// Each feature is under one outcome, the one it mainly serves, in the line that starts with "- **Features:**".
    @Test("The outcomes in Specs/README.md list every feature once, and no other")
    func outcomesListEveryFeatureOnce() throws {
        let listed = try Self.lines(of: "README.md")
            .filter { $0.hasPrefix("- **Features:**") }
            .flatMap(Self.featureLinks)
        let files = try FileManager.default.subpathsOfDirectory(atPath: Self.specs.path)
            .filter { $0.hasPrefix("Features/") && $0.hasSuffix(".feature") }
        #expect(!files.isEmpty, "No features found in \(Self.specs.path)")

        for file in files {
            let count = listed.count { $0 == file }
            #expect(count == 1, "\(file) is listed \(count) times")
        }
        for link in Set(listed).subtracting(files) {
            Issue.record("The outcomes link to \(link), which isn't there")
        }
    }

    /// An open question or a known problem that nobody tracks is soon forgotten.
    @Test("Every @wip and @undecided scenario has a link to its issue above the tag")
    func everyOpenScenarioLinksToItsIssue() throws {
        #expect(!FeatureFiles.shared.scenarios.isEmpty)
        for scenario in FeatureFiles.shared.scenarios
        where !Set(scenario.pickle.tags).isDisjoint(with: ["@wip", "@undecided"]) {
            let lines = try String(contentsOfFile: scenario.filePath, encoding: .utf8)
                .components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
            let above = lines[..<(scenario.pickle.line - 1)]
                .reversed()
                .prefix { $0.hasPrefix("@") || $0.hasPrefix("#") }
            #expect(
                above.contains { $0.contains("https://github.com/Joseph-Cursio/LintStudioUI/issues/") },
                "\(scenario.testDescription) has no issue link above its tag"
            )
        }
    }

    /// STEPS.md is what someone reads before writing a scenario, so it has to list the steps there are.
    @Test("Specs/STEPS.md lists every step once, and no other")
    func stepsDocumentListsEveryStepOnce() throws {
        // A row of its tables starts with the phrase, in backticks.
        let listed = try Self.lines(of: "STEPS.md").compactMap { line in
            line.hasPrefix("| `") ? line.dropFirst(3).split(separator: "`").first.map(String.init) : nil
        }
        let defined = try CoreSteps.registry().definitions.map(\.expression.source)
        #expect(listed.count == Set(listed).count, "STEPS.md lists a step twice")
        #expect(Set(defined).subtracting(listed).isEmpty, "Defined, but not in STEPS.md")
        #expect(Set(listed).subtracting(defined).isEmpty, "In STEPS.md, but not defined")
    }

    /// A phrase that nothing uses is one that no scenario has tried.
    @Test("A feature uses every step")
    func everyStepIsUsed() throws {
        let steps = FeatureFiles.shared.scenarios.flatMap(\.pickle.steps)
        for definition in try CoreSteps.registry().definitions {
            #expect(
                steps.contains { definition.expression.match($0.text) != nil },
                "No feature uses \"\(definition.expression.source)\""
            )
        }
    }
}
