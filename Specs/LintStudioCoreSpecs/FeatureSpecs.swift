//
//  FeatureSpecs.swift
//  LintStudioCoreSpecs
//
//  Runs every scenario in Specs/Features as a test case of its own
//

import Gherkin
import GherkinTesting
import Testing

@Suite("Specs: the scenarios in Specs/Features")
struct FeatureSpecs {
    /// A file that doesn't parse would otherwise run none of its scenarios, and read as passing.
    @Test("Every feature file parses")
    func everyFeatureFileParses() {
        FeatureFiles.shared.recordErrors()
    }

    /// A `@wip` scenario is expected not to pass yet, and fails once it does, so that the tag comes off.
    @Test("Scenario", arguments: FeatureFiles.shared.scenarios)
    func scenario(_ scenario: FeatureScenario) async throws {
        let runner = ScenarioRunner(registry: try CoreSteps.registry()) { SpecWorld() }
        scenario.record(
            await runner.run(scenario.pickle),
            addStepsTo: "Specs/LintStudioCoreSpecs/CoreSteps.swift, and the phrase to Specs/STEPS.md"
        )
    }

    /// In a `@wip` scenario, a step that no definition matches would pass for the known problem.
    @Test("Every step has one definition, and every scenario checks something")
    func everyStepIsDefined() throws {
        let registry = try CoreSteps.registry()
        for scenario in FeatureFiles.shared.scenarios {
            for step in scenario.pickle.steps {
                guard case .matched = registry.match(step) else {
                    Issue.record("\(scenario.testDescription): \(step.text)")
                    continue
                }
            }
            #expect(scenario.pickle.steps.contains { $0.type == .outcome }, "\(scenario.testDescription)")
        }
    }
}
