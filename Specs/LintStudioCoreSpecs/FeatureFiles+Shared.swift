//
//  FeatureFiles+Shared.swift
//  LintStudioCoreSpecs
//
//  The feature files that the tests read
//

import Foundation
import GherkinTesting

extension FeatureFiles {
    /// Specs/Features, beside this target's folder, so it is the checkout's wherever the package is built.
    static let shared = FeatureFiles(
        directory: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Features")
    )
}
