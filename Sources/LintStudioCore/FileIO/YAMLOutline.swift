//
//  YAMLOutline.swift
//  LintStudioCore
//
//  Tells which key or list item each line of a YAML file holds
//

import Foundation

/// The quotes and brackets that are open at the end of a line.
private struct YAMLSpan {
    private(set) var brackets: [Character] = []
    private var quote: Character?

    var isInQuotes: Bool { quote != nil }
    var isOpen: Bool { isInQuotes || !brackets.isEmpty }

    /// Reads one line of a value that starts with a quote or bracket, or that did on an earlier line.
    mutating func read(_ text: String) {
        var rest = Substring(text)
        // A quote only opens a text where a value starts: `[don't]` has none.
        var startsValue = true
        while let character = rest.popFirst() {
            if let open = quote {
                readQuoted(character, open: open, rest: &rest)
                startsValue = false
            } else if character.isWhitespace {
                if rest.first == "#" { return }
            } else if startsValue, character == "\"" || character == "'" {
                quote = character
            } else {
                readBracket(character)
                startsValue = "[{,:".contains(character)
            }
            if !isOpen { return }
        }
    }

    private mutating func readQuoted(_ character: Character, open: Character, rest: inout Substring) {
        if character == "\\", open == "\"" {
            rest = rest.dropFirst()
        } else if character == open {
            // Two single quotes in a row stand for one.
            if open == "'", rest.first == "'" {
                rest = rest.dropFirst()
            } else {
                quote = nil
            }
        }
    }

    private mutating func readBracket(_ character: Character) {
        if character == "[" || character == "{" {
            brackets.append(character)
        } else if character == "]" || character == "}" {
            _ = brackets.popLast()
        }
    }
}

/// Reads the lines of a YAML file in order, and keeps what the next one depends on.
private struct YAMLLineReader {
    /// An open key or item, and the column it starts at.
    private struct Level {
        let column: Int
        let component: YAMLOutline.Component
        /// The number of the item, if it is one.
        var item: Int?
    }

    /// A block scalar, whose text is as deep as its first line, and at any rate deeper than `parentColumn`.
    private struct BlockScalar {
        let parentColumn: Int
        var textColumn: Int?
    }

    /// The lines of each item, without blank ones and comments.
    private(set) var itemLines: [[String]] = []
    private var levels: [Level] = []
    private var blockScalar: BlockScalar?
    private var span = YAMLSpan()
    /// The column of the key or item whose text without quotes was read last. Deeper lines continue it.
    private var plainTextColumn: Int?

    mutating func read(_ line: String) -> YAMLOutline.Line {
        let indent = line.prefix { $0 == " " }.count
        // With a carriage return at its end, if the file has those.
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let wasInBlockScalar = blockScalar != nil
        let found = content(of: trimmed, at: indent)
        if found != .blank, found != .comment {
            for item in levels.compactMap(\.item) { itemLines[item].append(trimmed) }
        }
        return YAMLOutline.Line(
            content: found, indent: indent, endsBlockScalar: wasInBlockScalar && found != .text
        )
    }

    private mutating func content(of text: String, at indent: Int) -> YAMLOutline.Content {
        if span.isInQuotes {
            span.read(text)
            return .text
        }
        if text.isEmpty { return blockScalar == nil ? .blank : .text }
        if continuesBlockScalar(at: indent) { return .text }
        if text.hasPrefix("#") {
            plainTextColumn = nil
            return .comment
        }
        if span.isOpen { return bracketEntry(text) }
        if indent == 0, text == "---" || text == "..." || text.hasPrefix("%") { return .blank }
        if let plainTextColumn, indent > plainTextColumn { return .text }
        return blockEntry(text, at: indent)
    }

    /// Whether a line at `indent` is part of the open block scalar. Closes it otherwise.
    private mutating func continuesBlockScalar(at indent: Int) -> Bool {
        guard let open = blockScalar else { return false }
        if indent >= open.textColumn ?? (open.parentColumn + 1) {
            blockScalar?.textColumn = open.textColumn ?? indent
            return true
        }
        blockScalar = nil
        return false
    }

    // MARK: - Block style

    private mutating func blockEntry(_ text: String, at indent: Int) -> YAMLOutline.Content {
        var rest = Substring(text)
        var column = indent
        var entry: YAMLOutline.Entry?

        // An item can hold another, or a mapping's first key, on its own line.
        while rest == "-" || rest.hasPrefix("- ") || rest.hasPrefix("-\t") {
            while let level = levels.last, level.column > column || (level.column == column && level.item != nil) {
                levels.removeLast()
            }
            let item = rest.dropFirst().drop(while: \.isWhitespace)
            let component = YAMLOutline.Component.item(YAMLScalar.identity(of: item))
            levels.append(Level(column: column, component: component, item: itemLines.count))
            itemLines.append([])
            entry = entry ?? openEntry()
            column += rest.count - item.count
            rest = item
        }
        rest = YAMLScalar.withoutProperties(rest)
        if let (key, value) = YAMLScalar.splitKey(rest) {
            while let level = levels.last, level.column >= column { levels.removeLast() }
            levels.append(Level(column: column, component: .key(key)))
            entry = entry ?? openEntry()
            rest = value
        }
        openValue(YAMLScalar.withoutProperties(rest), parentColumn: levels.last?.column ?? -1)
        return entry.map { .entry($0) } ?? .other
    }

    private func openEntry() -> YAMLOutline.Entry {
        YAMLOutline.Entry(path: levels.map(\.component), items: levels.compactMap(\.item))
    }

    /// Notes what `value` leaves open for the next lines.
    private mutating func openValue(_ value: Substring, parentColumn: Int) {
        plainTextColumn = nil
        switch value.first {
        case "|", ">":
            let depth = value.dropFirst().prefix(2).compactMap(\.wholeNumberValue).first
            blockScalar = BlockScalar(parentColumn: parentColumn, textColumn: depth.map { max(parentColumn, 0) + $0 })

        case "\"", "'", "[", "{":
            span.read(String(value))

        case nil, "#":
            // The value, if there is one, is on the next line.
            break

        default:
            plainTextColumn = parentColumn
        }
    }

    // MARK: - In brackets

    private mutating func bracketEntry(_ text: String) -> YAMLOutline.Content {
        let brackets = span.brackets
        span.read(text)
        guard brackets.count == 1, let first = text.first, "[]{},".contains(first) == false else { return .other }
        let component: YAMLOutline.Component
        if brackets == ["["] {
            component = .item(YAMLScalar.firstInBrackets(text))
        } else if let (key, _) = YAMLScalar.splitKey(Substring(text)) {
            component = .key(key)
        } else {
            return .other
        }
        let around = openEntry()
        return .entry(YAMLOutline.Entry(path: around.path + [component], items: around.items))
    }
}

/// What each line of a YAML file holds, read line by line: the package has no YAML parser, and a parser's tree has no
/// comments.
///
/// It follows indentation, lists and mappings in block style, and texts and brackets that span several lines. Of a
/// collection in brackets it sees the entries that start a line, if the brackets are not nested. It skips what it
/// doesn't understand.
struct YAMLOutline {
    /// One step on the way from the top of the file to a line.
    enum Component: Hashable, Sendable {
        case key(String)
        /// A list item, by its first line, as a list may be written back in another order. `nil` if that line doesn't
        /// tell what the item is, as with `- |`.
        case item(String?)
    }

    /// A key or list item, by the way to it.
    struct Entry: Hashable, Sendable {
        let path: [Component]
        /// The numbers of the list items it is in, or is itself.
        let items: [Int]
    }

    /// An entry told from others with the same path: by all the lines of the items it is in, and by its order among
    /// those that share these too.
    struct Place: Hashable, Sendable {
        let path: [Component]
        let itemLines: [[String]]
        let occurrence: Int
    }

    enum Content: Hashable, Sendable {
        /// Nothing, or a document marker.
        case blank
        case comment
        /// Part of a text that started on an earlier line.
        case text
        case entry(Entry)
        case other
    }

    struct Line: Sendable {
        let content: Content
        let indent: Int
        /// Whether a block scalar (`key: |`) comes right above, so that a deeper line here would be part of it.
        let endsBlockScalar: Bool
    }

    let lines: [Line]
    /// The place of each entry, by the index of its line.
    let places: [Int: Place]
    /// The paths that are enough to tell an entry from the others here.
    let distinctPaths: Set<[Component]>

    init(lines texts: [String]) {
        var reader = YAMLLineReader()
        let read = texts.map { reader.read($0) }
        let entries = read.enumerated().compactMap { index, line -> (index: Int, entry: Entry)? in
            if case .entry(let entry) = line.content { (index, entry) } else { nil }
        }
        let counts = Dictionary(entries.map { ($0.entry.path, 1) }, uniquingKeysWith: +)

        var found: [Int: Place] = [:]
        var occurrences: [Place: Int] = [:]
        for (index, entry) in entries {
            let first = Place(path: entry.path, itemLines: entry.items.map { reader.itemLines[$0] }, occurrence: 0)
            let occurrence = occurrences[first, default: 0]
            occurrences[first] = occurrence + 1
            found[index] = Place(path: first.path, itemLines: first.itemLines, occurrence: occurrence)
        }
        self.lines = read
        self.places = found
        distinctPaths = Set(counts.filter { $0.value == 1 && !$0.key.contains(.item(nil)) }.keys)
    }
}
