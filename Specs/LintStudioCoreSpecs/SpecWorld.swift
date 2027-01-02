//
//  SpecWorld.swift
//  LintStudioCoreSpecs
//
//  What one scenario has set up and found
//

import Foundation
import Gherkin
import LintStudioCore

/// The state that one scenario builds up. Each scenario has its own.
final class SpecWorld {
    /// How a step that could fail went.
    enum Outcome<Value> {
        case success(Value)
        /// The message that an app would show.
        case failure(String)

        /// What came out, or a failure with the message that came instead.
        func value(of what: String) throws -> Value {
            switch self {
            case .success(let value): return value
            case .failure(let message): throw StepFailure("\(what) failed: \(message)")
            }
        }

        /// The message of the error, or a failure if there was none.
        func message(of what: String) throws -> String {
            switch self {
            case .success: throw StepFailure("\(what) succeeded.")
            case .failure(let message): return message
            }
        }
    }

    private var openFolder: SpecFolder?

    // MARK: - Files

    /// The last save: how it went.
    var save: Outcome<Void>?
    /// What a program read while the file was being saved, if it was not one of the whole texts.
    var damagedReads: [String]?

    // MARK: - Tools

    var tool = ToolSetup()
    var toolInput: Data?
    var run: Outcome<CLIToolResult>?
    /// How long that run took, if it is one that a scenario may ask this of.
    var runDuration: Duration?

    // MARK: - Texts

    var oldText: String?
    var newText: String?
    var diff: [ShownDiffLine]?
    var mergedYAML: String?
    var written: [String]?
    var page: String?

    // MARK: - Git

    var answer: Outcome<[String]>?

    /// The scenario's folder, which is made when a step first needs it.
    func folder() throws -> SpecFolder {
        if let openFolder { return openFolder }
        let folder = try SpecFolder()
        openFolder = folder
        return folder
    }

    /// `value`, or a failure that says which step has to come first.
    func require<Value>(_ value: Value?, after step: String) throws -> Value {
        guard let value else {
            throw StepFailure("\"\(step)\" has to come before this step.")
        }
        return value
    }
}
