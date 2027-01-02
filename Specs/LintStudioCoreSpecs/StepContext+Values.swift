//
//  StepContext+Values.swift
//  LintStudioCoreSpecs
//
//  Reads what a step was given
//

import Foundation
import Gherkin

extension StepContext {
    /// The step's whole number at `index` among its parameters.
    func int(_ index: Int) throws -> Int {
        guard arguments.indices.contains(index), case .int(let value) = arguments[index] else {
            throw StepFailure("Parameter \(index) of \"\(step.text)\" isn't a whole number.")
        }
        return value
    }

    /// The step's text at `index` among its parameters, without its quotes.
    func text(_ index: Int) throws -> String {
        guard arguments.indices.contains(index) else {
            throw StepFailure("\"\(step.text)\" has no parameter \(index).")
        }
        return arguments[index].text
    }

    /// The lines under the step, each with a line break after it.
    func lines() throws -> String {
        try docString().content + "\n"
    }

    /// The rows under the table's header, which has to be `header`.
    func rows(under header: [String]) throws -> [[String]] {
        let table = try dataTable()
        try expectEqual(table.header ?? [], header, what: "The table's first row")
        return Array(table.rows.dropFirst())
    }

    /// The table's two columns, as names and values.
    func pairs() throws -> [(name: String, value: String)] {
        try dataTable().rows.map { row in
            guard row.count == 2 else {
                throw StepFailure("The table needs two columns: a name and its value.")
            }
            return (row[0], row[1])
        }
    }
}
