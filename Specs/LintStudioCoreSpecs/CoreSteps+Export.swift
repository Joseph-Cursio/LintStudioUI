//
//  CoreSteps+Export.swift
//  LintStudioCoreSpecs
//
//  The steps about exported reports
//

import Foundation
import Gherkin
import LintStudioCore

extension CoreSteps {
    static func defineExportSteps(in registry: inout StepRegistry<SpecWorld>) throws {
        try registry.define("these values are escaped for a CSV file:") { world, context in
            world.written = try context.dataTable().singleColumn().map { CSVEscaping.escape(withReturns($0)) }
        }
        try registry.define("these values are escaped for a web page:") { world, context in
            world.written = try context.dataTable().singleColumn().map(HTMLEscaping.escape)
        }
        try registry.define("they are written as:") { world, context in
            let written = try world.require(world.written, after: "these values are escaped for ...")
            let expected = try context.dataTable().singleColumn().map(withReturns)
            try expectEqual(
                rows: written.map { [withVisibleBreaks($0)] },
                expected.map { [withVisibleBreaks($0)] },
                what: "The written values"
            )
        }
        try registry.define("a report is made with:") { world, context in
            world.page = try page(from: context.pairs())
        }
        try registry.define("the page has:") { world, context in
            let page = try world.require(world.page, after: "a report is made with:")
            try expectEqual(
                rows: parts(of: page).map { [$0.name, $0.value] },
                context.pairs().map { [$0.name, $0.value] },
                what: "The page"
            )
        }
    }

    // MARK: - Line breaks in a table's cells

    /// A cell's `\n` is a line break already. Its `\r` is still two characters.
    private static func withReturns(_ cell: String) -> String {
        cell.replacingOccurrences(of: "\\r", with: "\r")
    }

    /// The opposite, for a message that shows where two values differ.
    private static func withVisibleBreaks(_ value: String) -> String {
        value.unicodeScalars
            .map { ["\r": "\\r", "\n": "\\n"][$0] ?? String($0) }
            .joined()
    }

    // MARK: - The report

    private static func page(from parts: [(name: String, value: String)]) throws -> String {
        let values = Dictionary(parts) { first, _ in first }
        let unknown = Set(values.keys).subtracting(["title", "time", "footer", "body"])
        guard unknown.isEmpty, let title = values["title"], let time = values["time"], let body = values["body"] else {
            throw StepFailure("A report has a title, a time, a body and perhaps a footer, and nothing else.")
        }
        guard let footer = values["footer"] else {
            return HTMLReportTemplate.wrapInHTML(title: title, timestamp: time, body: body)
        }
        return HTMLReportTemplate.wrapInHTML(title: title, timestamp: time, body: body, footerText: footer)
    }

    /// The five parts of the page that differ from report to report, as they are in its HTML.
    private static func parts(of page: String) throws -> [(name: String, value: String)] {
        let pattern = #/
            \A<!DOCTYPE\ html>.*<title>(?<window>.*?)</title>.*
            <h1>(?<heading>.*?)</h1>\s*
            <p\ class="timestamp">(?<time>.*?)</p>\s*
            (?<body>.*?)\s*
            <div\ class="footer">(?<footer>.*?)</div>\s*</body>\s*</html>\Z
            /#.dotMatchesNewlines()
        guard let found = page.wholeMatch(of: pattern) else {
            throw StepFailure("The page hasn't the parts of a report:\n\(page)")
        }
        return [
            ("window title", String(found.window)),
            ("heading", String(found.heading)),
            ("time", String(found.time)),
            ("body", String(found.body)),
            ("footer", String(found.footer)),
        ]
    }
}
