//
//  CoreSteps.swift
//  LintStudioCoreSpecs
//
//  The steps that the features in Specs/Features use
//

import Gherkin

/// Exactly the steps that Specs/STEPS.md lists, so a new phrase goes in both. Each area has an extension of its own.
enum CoreSteps {
    static func registry() throws -> StepRegistry<SpecWorld> {
        var registry = StepRegistry<SpecWorld>()
        try defineFileSteps(in: &registry)
        try defineSavingSteps(in: &registry)
        try defineToolSetupSteps(in: &registry)
        try defineToolRunSteps(in: &registry)
        try defineYAMLSteps(in: &registry)
        try defineDiffSteps(in: &registry)
        try defineExportSteps(in: &registry)
        try defineGitSteps(in: &registry)
        return registry
    }
}
