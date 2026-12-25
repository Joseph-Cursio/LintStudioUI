//
//  YAMLScalar.swift
//  LintStudioCore
//
//  Reads YAML keys and values the way they compare
//

import Foundation

/// Reads keys and values the way they compare, whatever their quotes.
enum YAMLScalar {
    /// The key at the start of `text` and what follows its colon, if there is one.
    static func splitKey(_ text: Substring) -> (key: String, value: Substring)? {
        if let (key, rest) = unquoted(text) {
            let rest = rest.drop(while: \.isWhitespace)
            guard rest.first == ":", rest.dropFirst().first?.isWhitespace ?? true else { return nil }
            return (key, rest.dropFirst().drop(while: \.isWhitespace))
        }
        guard let first = text.first, "[]{}#|>\"'".contains(first) == false else { return nil }
        let plain = withoutComment(text)
        var index = plain.startIndex
        while let colon = plain[index...].firstIndex(of: ":") {
            index = plain.index(after: colon)
            if index == plain.endIndex || plain[index].isWhitespace {
                let key = plain[..<colon].trimmingCharacters(in: .whitespaces)
                // The rest of `text`, comment included: a `#` in the value's quotes doesn't start one.
                return (key, text[index...].drop(while: \.isWhitespace))
            }
        }
        return nil
    }

    /// What the first line of an item says it is: its text, or its first key and value. `nil` if that is on the next
    /// lines.
    static func identity(of content: Substring) -> String? {
        var rest = withoutProperties(content)
        var dashes = ""
        while rest == "-" || rest.hasPrefix("- ") {
            dashes += "- "
            rest = withoutProperties(rest.dropFirst().drop(while: \.isWhitespace))
        }
        guard let first = rest.first, "|>#".contains(first) == false else { return nil }
        if let (key, value) = splitKey(rest) {
            return dashes + key + ": " + scalar(withoutProperties(value))
        }
        return dashes + scalar(rest)
    }

    /// The first value of a line in brackets.
    static func firstInBrackets(_ text: String) -> String {
        if let (value, _) = unquoted(Substring(text)) { return value }
        return withoutComment(text.prefix { !",]".contains($0) }).trimmingCharacters(in: .whitespaces)
    }

    /// `value` without the tag (`!!str`) and anchor (`&name`) before it.
    static func withoutProperties(_ value: Substring) -> Substring {
        var value = value
        while let first = value.first, first == "!" || first == "&" {
            value = value.drop { !$0.isWhitespace }.drop(while: \.isWhitespace)
        }
        return value
    }

    private static func scalar(_ text: Substring) -> String {
        unquoted(text)?.value ?? withoutComment(text).trimmingCharacters(in: .whitespaces)
    }

    private static func withoutComment(_ text: Substring) -> Substring {
        if text.first == "#" { return "" }
        var previous: Character?
        for index in text.indices {
            if text[index] == "#", previous?.isWhitespace == true { return text[..<index] }
            previous = text[index]
        }
        return text
    }

    /// The text in quotes at the start of `text` and what follows them, if it starts with quotes that close.
    private static func unquoted(_ text: Substring) -> (value: String, rest: Substring)? {
        guard let quote = text.first, quote == "\"" || quote == "'" else { return nil }
        var value = ""
        var rest = text.dropFirst()
        while let character = rest.popFirst() {
            if character == quote {
                guard quote == "'", rest.first == "'" else { return (value, rest) }
                rest = rest.dropFirst()
                value.append("'")
            } else if character == "\\", quote == "\"" {
                value.append(unescaped(&rest))
            } else {
                value.append(character)
            }
        }
        return nil
    }

    private static let escapes: [Character: Character] = [
        "0": "\0", "a": "\u{07}", "b": "\u{08}", "t": "\t", "n": "\n", "v": "\u{0B}", "f": "\u{0C}", "r": "\r",
        "e": "\u{1B}", "N": "\u{85}", "_": "\u{A0}", "L": "\u{2028}", "P": "\u{2029}",
    ]
    private static let numberLengths: [Character: Int] = ["x": 2, "u": 4, "U": 8]

    /// The character that the escape at the start of `rest` stands for, taking it off. The backslash is off already.
    private static func unescaped(_ rest: inout Substring) -> String {
        guard let code = rest.popFirst() else { return "" }
        guard let length = numberLengths[code] else { return String(escapes[code] ?? code) }
        let digits = rest.prefix(length)
        rest = rest.dropFirst(length)
        return UInt32(digits, radix: 16).flatMap(Unicode.Scalar.init).map(String.init) ?? ""
    }
}
