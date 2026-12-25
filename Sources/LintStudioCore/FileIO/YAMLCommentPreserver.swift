//
//  YAMLCommentPreserver.swift
//  LintStudioCore
//
//  Extracts and reinserts YAML comments across parse/serialize cycles
//

import Foundation

/// Preserves YAML comments that would otherwise be lost during parsing.
///
/// Only whole lines are comments here: one after a value on the same line is lost.
/// So is one that stands above no key or list item, such as the last lines of a file.
///
/// YAML parsers (including Yams) discard comments. This utility extracts
/// comment lines and their positions from the original file, then reinserts
/// them into the serialized output at matching locations.
public struct YAMLCommentPreserver: Sendable {
    /// A comment line with its original context.
    public struct CommentEntry: Sendable {
        /// The full comment line (including `#` prefix and whitespace).
        public let line: String
        /// The YAML key on the line immediately following this comment, if any.
        public let followingKey: String?

        public init(line: String, followingKey: String?) {
            self.line = line
            self.followingKey = followingKey
        }
    }

    /// A comment line, or a blank one after it, and how it is indented.
    private struct PlacedComment {
        let text: String
        let indent: Int
        /// Whether it is as deep as the line it stands above. If so, it is as deep as that line is in the output, and
        /// if not, as it was: a key or item commented out at the end of a list is deeper than the key after it.
        let isAligned: Bool
    }

    /// The extracted comments from the original YAML content.
    public let comments: [CommentEntry]

    /// The ordering of top-level keys in the original YAML content.
    public let keyOrder: [String]

    /// The keys and list items of the original.
    private let original: YAMLOutline

    /// The comment lines above each key and list item, in their order.
    private let placedComments: [YAMLOutline.Place: [PlacedComment]]

    /// The same, for those that are the only ones with their path.
    private let commentsByPath: [[YAMLOutline.Component]: [PlacedComment]]

    /// Extracts comments and key ordering from raw YAML content.
    public init(yamlContent: String) {
        let lines = Self.lines(of: yamlContent).map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        var extracted: [CommentEntry] = []
        var keys: [String] = []
        let outline = YAMLOutline(lines: lines)

        for (idx, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Track top-level key order
            if !trimmed.hasPrefix("#"), !trimmed.isEmpty, !line.hasPrefix(" ") {
                if let colonIndex = trimmed.firstIndex(of: ":") {
                    let key = String(trimmed[trimmed.startIndex..<colonIndex])
                        .trimmingCharacters(in: .whitespaces)
                    if !key.isEmpty {
                        keys.append(key)
                    }
                }
            }

            // Extract comment lines
            if outline.lines[idx].content == .comment {
                let followingKey = Self.findFollowingKey(
                    lines: lines,
                    afterIndex: idx
                )
                extracted.append(CommentEntry(line: line, followingKey: followingKey))
            }
        }

        self.comments = extracted
        self.keyOrder = keys
        self.original = outline
        self.placedComments = Self.placedComments(in: lines, outline: outline)
        self.commentsByPath = Dictionary(
            placedComments.filter { outline.distinctPaths.contains($0.key.path) }.map { ($0.key.path, $0.value) }
        ) { first, _ in first }
    }

    /// Finds the key or list item each comment line stands above.
    private static func placedComments(
        in lines: [String],
        outline: YAMLOutline
    ) -> [YAMLOutline.Place: [PlacedComment]] {
        var placed: [YAMLOutline.Place: [PlacedComment]] = [:]
        var waiting: [(text: String, indent: Int)] = []
        for (index, line) in outline.lines.enumerated() {
            let text = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)
            switch line.content {
            case .blank:
                // One between comments, or below them, sets a file's header apart. A document marker isn't kept.
                if text.isEmpty, !waiting.isEmpty { waiting.append(("", 0)) }

            case .comment:
                waiting.append((text, line.indent))

            case .entry:
                guard !waiting.isEmpty, let place = outline.places[index] else { continue }
                placed[place] = waiting.map { comment in
                    PlacedComment(
                        text: comment.text, indent: comment.indent, isAligned: comment.indent == line.indent
                    )
                }
                waiting = []

            case .text, .other:
                waiting = []
            }
        }
        return placed
    }

    /// Finds the YAML key on the first non-comment, non-empty line after the given index.
    private static func findFollowingKey(lines: [String], afterIndex: Int) -> String? {
        for idx in (afterIndex + 1)..<lines.count {
            let trimmed = lines[idx].trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("#") { continue }
            if let colonIndex = trimmed.firstIndex(of: ":") {
                let key = String(trimmed[trimmed.startIndex..<colonIndex])
                    .trimmingCharacters(in: .whitespaces)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                return key.isEmpty ? nil : key
            }
            return nil
        }
        return nil
    }

    /// Reinserts preserved comments into serialized YAML output.
    ///
    /// Each comment is placed above the key or list item it stood above, however
    /// that is quoted and wherever in the same mapping or list it is now. Several
    /// lines keep their order. A comment whose key or item is absent from the
    /// output has lost its anchor and is discarded — appending it to the end of
    /// the file would corrupt the trailing layout (a stray blank line and a
    /// missing final newline).
    ///
    /// A list item is known by its first line, or by all its lines when another
    /// item starts with the same one. If those are written differently, apart from
    /// the quotes in the first, the item counts as absent.
    public func reinsertComments(into yamlContent: String) -> String {
        guard !placedComments.isEmpty else { return yamlContent }
        let lines = Self.lines(of: yamlContent)
        let output = YAMLOutline(lines: lines)
        let commented = lines.enumerated().flatMap { index, text -> [String] in
            guard let place = output.places[index], let above = comments(above: place, in: output) else {
                return [text]
            }
            let line = output.lines[index]
            return above.map { comment in
                let isTooDeep = line.endsBlockScalar && comment.indent > line.indent
                let depth = comment.isAligned || isTooDeep ? line.indent : comment.indent
                return String(repeating: " ", count: depth) + comment.text
            } + [text]
        }
        return commented.joined(separator: "\n")
    }

    /// Splits `text` by scalars: to `String`, a carriage return and a line feed are one character.
    private static func lines(of text: String) -> [String] {
        text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// The comments of the key or item at `place` in `output`. Its path is enough when it was and is the only one
    /// with it.
    private func comments(above place: YAMLOutline.Place, in output: YAMLOutline) -> [PlacedComment]? {
        if original.distinctPaths.contains(place.path), output.distinctPaths.contains(place.path) {
            return commentsByPath[place.path]
        }
        return placedComments[place]
    }
}
