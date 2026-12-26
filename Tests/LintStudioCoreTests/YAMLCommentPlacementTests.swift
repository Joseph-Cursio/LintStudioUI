//
//  YAMLCommentPlacementTests.swift
//  LintStudioCoreTests
//
//  Tests for where comments go back in the serialized output
//

import Foundation
@testable import LintStudioCore
import Testing

@MainActor
@Suite("YAML comment placement")
struct YAMLCommentPlacementTests {
    /// The output with the comments of `original` in it, once it has survived a second save unchanged.
    private func saved(_ original: String, as output: String) -> String {
        let once = YAMLCommentPreserver(yamlContent: original).reinsertComments(into: output)
        #expect(YAMLCommentPreserver(yamlContent: once).reinsertComments(into: output) == once)
        return once
    }

    /// `yaml` without its comment lines, as a serializer that changes nothing else writes it.
    private func withoutComments(_ yaml: String) -> String {
        yaml.components(separatedBy: "\n")
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
            .joined(separator: "\n")
    }

    @Test("A file that didn't change keeps every comment where it was", arguments: [
        // Several lines above one key.
        "# First line\n# Second line\n# Third line\nexcluded:\n  - Pods\n",
        // A nested key that is also a top-level one, before and after it.
        "excluded:\n  - Pods\nrules:\n  todo:\n    # Only there\n    excluded:\n      - Tests\n",
        "rules:\n  # One\n  todo:\n    # Two\n    excluded:\n      - Tests\n# Everywhere\nexcluded:\n  - Pods\n",
        // The same key under two rules.
        "rules:\n  a:\n    severity: error\n  b:\n    # Not yet\n    severity: warning\n",
        // List items, indented or not, and the same item in two lists.
        "excluded:\n  # Not ours\n  - Pods\n  # Built\n  # by a script\n  - Generated\n",
        "excluded:\n# Not ours\n- Pods\nincluded:\n- Pods\n# Built\n- Generated\n",
        "excluded:\n  - Pods\nincluded:\n  # Here\n  - Pods\n",
        // An item twice in one list.
        "excluded:\n  - Pods\n  # Again\n  - Pods\n",
        // Items that are mappings or lists themselves.
        "layers:\n  # One\n  - name: core\n    # Two\n    paths:\n      # Three\n      - Core\n  - name: ui\n",
        "pairs:\n  - - a\n    # Second\n    - b\n",
        // Keys and items holding a colon or a hash.
        "excluded:\n  # A link\n  - \"http://a.b/#top\"\n  # Time\n  - 12:30\n\"a: b\":\n  # Inside\n  \"c # d\": 1\n",
        // Values on several lines, holding what looks like comments and keys.
        "regex: |\n  # not a comment\n  excluded: x\n# A comment\nexcluded:\n  - Pods\n",
        "text: \"one\n  # not a comment\n  excluded: x\"\n# A comment\nexcluded: 1\n",
    ])
    func unchangedFile(yaml: String) {
        #expect(saved(yaml, as: withoutTextLinesTouched(yaml)) == yaml)
    }

    /// `withoutComments`, except for the lines of a text that only look like comments.
    private func withoutTextLinesTouched(_ yaml: String) -> String {
        let marked = yaml.replacingOccurrences(of: "# not a comment", with: "@not a comment")
        return withoutComments(marked).replacingOccurrences(of: "@not a comment", with: "# not a comment")
    }

    @Test("A comment follows its key or item when the order changes")
    func reordered() {
        let original = "disabled:\n  # Too noisy\n  - todo\n  # Crashes\n  - braces\n# Ours\nexcluded:\n  - Pods\n"
        let output = "excluded:\n  - Pods\ndisabled:\n  - braces\n  - todo\n"
        #expect(saved(original, as: output)
            == "# Ours\nexcluded:\n  - Pods\ndisabled:\n  # Crashes\n  - braces\n  # Too noisy\n  - todo\n")
    }

    @Test("Quotes and trailing comments make no difference to a key or an item")
    func differentQuoting() {
        let original = """
        excluded:
          # One
          - Tests/ # trailing
          # Two
          - 'It''s'
          # Three
          - "A\\\\B"
        rules:
          # Four
          Force Try: # trailing
            # Five
            'severity': error
        """
        let output = """
        "excluded":
          - "Tests/"
          - "It's"
          - 'A\\B'
        rules:
          "Force Try":
            severity: "error"
        """
        #expect(saved(original, as: output) == """
        "excluded":
          # One
          - "Tests/"
          # Two
          - "It's"
          # Three
          - 'A\\B'
        rules:
          # Four
          "Force Try":
            # Five
            severity: "error"
        """)
    }

    @Test("A comment is indented like the line it goes above")
    func differentIndentation() {
        let original = "excluded:\n# One\n- Pods\nrules:\n   # Two\n   todo:\n      # Three\n      severity: error"
        let output = "excluded:\n  - Pods\nrules:\n  todo:\n    severity: error"
        #expect(saved(original, as: output)
            == "excluded:\n  # One\n  - Pods\nrules:\n  # Two\n  todo:\n    # Three\n    severity: error")
    }

    @Test("Comments in a list in brackets go above its items")
    func flowList() {
        let original = "excluded: [\n  # One\n  \"Pods\",\n  # Two\n  Tests/,\n]\n# Three\nincluded: [Sources]"
        let output = "excluded:\n  - Pods\n  - Tests/\nincluded:\n  - Sources"
        #expect(saved(original, as: output)
            == "excluded:\n  # One\n  - Pods\n  # Two\n  - Tests/\n# Three\nincluded:\n  - Sources")
    }

    @Test("A comment whose key or item is gone goes too, even when another place has the same name")
    func anchorGone() {
        let original = """
        excluded:
          # Gone
          - Pods
          - Tests
        rules:
          todo:
            # Gone too
            excluded:
              - Pods
        """
        let output = "excluded:\n  - Tests\nincluded:\n  - Pods\nrules:\n  todo:\n    severity: error"
        #expect(saved(original, as: output) == output)
    }

    @Test("A comment does not become part of the text above it")
    func afterABlockScalar() {
        let original = "a: 1\n      # Deep\nb: 2"
        let output = "a: |\n  text\nb: 2"
        #expect(saved(original, as: output) == "a: |\n  text\n# Deep\nb: 2")
    }

    @Test("A header above the document marker stays at the top")
    func aboveTheDocumentMarker() {
        #expect(saved("# Header\n---\nexcluded: 1", as: "excluded: 1") == "# Header\nexcluded: 1")
    }

    @Test("Lines of a text are not comments")
    func textIsNotAComment() {
        let preserver = YAMLCommentPreserver(yamlContent: "a: |\n  # text\n  b\n# comment\nc: 1")
        #expect(preserver.comments.map(\.line) == ["# comment"])
        #expect(preserver.comments.map(\.followingKey) == ["c"])
    }

    @Test("Line endings in the output stay as they are")
    func lineEndings() {
        let output = "excluded:\r\n  - Pods\r\n"
        #expect(YAMLCommentPreserver(yamlContent: "excluded:\n  # One\n  - Pods\n").reinsertComments(into: output)
            == "excluded:\r\n  # One\n  - Pods\r\n")
        #expect(saved("# One\r\nexcluded:\r\n  # Two\r\n  - Pods\r\n", as: "excluded:\n  - Pods\n")
            == "# One\nexcluded:\n  # Two\n  - Pods\n")
    }

    /// A file, the output it is saved as, and that output with the comments in it.
    struct Save: Sendable {
        let original: String
        let output: String
        let expected: String
    }

    nonisolated private static let saves = [
        // One commented out at the end of a list keeps its depth.
        Save(original: "a:\n  - x\n  # - y\nb: 1", output: "a:\n    - x\nb: 1", expected: "a:\n    - x\n  # - y\nb: 1"),
        // Below a block scalar it doesn't, even when the next key opens another.
        Save(original: "a: 1\n  # c\nb: |\n  t", output: "a: |\n  x\nb: |\n  t", expected: "a: |\n  x\n# c\nb: |\n  t"),
        // Blank lines around comments stay.
        Save(original: "# h\n\n# c\n\na: 1", output: "a: 1", expected: "# h\n\n# c\n\na: 1"),
        // One above a closing bracket isn't the next key's.
        Save(original: "a: [\n  x\n  # c\n]\nb: 1", output: "a:\n  - x\nb: 1", expected: "a:\n  - x\nb: 1"),
        // A mapping in braces, and an item right before the bracket.
        Save(original: "a: {\n  # c\n  x: 1 }\nb: 1", output: "a:\n  x: 1\nb: 1", expected: "a:\n  # c\n  x: 1\nb: 1"),
        Save(original: "a: [\n  # c\n  x]", output: "a:\n  - x", expected: "a:\n  # c\n  - x"),
        // Items that are mappings, in another order and with other quotes.
        Save(
            original: "- k: 1\n# c\n- k: \"2\"", output: "- 'k': 2\n- k: 1", expected: "# c\n- 'k': 2\n- k: 1"
        ),
        // Items that start alike are told apart by the rest.
        Save(
            original: "# A\n- t: x\n  p: 1\n# B\n- t: x\n  # P\n  p: 2", output: "- t: x\n  p: 2",
            expected: "# B\n- t: x\n  # P\n  p: 2"
        ),
        Save(
            original: "# A\n- t: x\n  p: 1\n# B\n- t: x\n  p: 2", output: "- t: x\n  p: 2\n- t: x\n  p: 1",
            expected: "# B\n- t: x\n  p: 2\n# A\n- t: x\n  p: 1"
        ),
        Save(
            original: "# A\n- |\n  one\n# B\n- |\n  two", output: "- |\n  two", expected: "# B\n- |\n  two"
        ),
        // An item on the lines below its dash is no empty text.
        Save(original: "# c\n-\n  k: 1", output: "- ''", expected: "- ''"),
        // A changed value elsewhere in an item that starts like no other.
        Save(original: "# c\n- k: 1\n  p: 1", output: "- k: 1\n  p: 2", expected: "# c\n- k: 1\n  p: 2"),
        // Tags and anchors, and quotes in a list in a list.
        Save(original: "# c\n&x a: 1\n# d\nb: !!str 2", output: "a: 1\nb: 2", expected: "# c\na: 1\n# d\nb: 2"),
        Save(original: "# c\n- - \"a\"\n  - b", output: "- - a\n  - b", expected: "# c\n- - a\n  - b"),
        // Escapes, as LintConfigurationWriter writes them.
        Save(
            original: #"# c\#n- "\u00e9\x41\U0001F600\t\"""#, output: "- 'éA😀\t\"'", expected: "# c\n- 'éA😀\t\"'"
        ),
        // Texts that only look alike.
        Save(original: "- x#y\n# c\n- x#z", output: "- x#y", expected: "- x#y"),
        Save(original: "# c\n- 12:30", output: "- \"12:30\"", expected: "# c\n- \"12:30\""),
        Save(original: "%YAML 1.2\n# c\n---\na: 1", output: "a: 1", expected: "# c\na: 1"),
        Save(original: "# c\n-\tx", output: "- x", expected: "# c\n- x"),
    ]

    @Test("Comments go back above their own key or item", arguments: saves)
    func placement(save: Save) {
        #expect(saved(save.original, as: save.output) == save.expected)
    }

    @Test("Only real comments are found", arguments: [
        "a: \"x\n  # t\n  \\\" # t\n  \"\n# c\nb: 1",
        "a: 'x\n  # t\n  it''s\n  # t'\n# c\nb: 1",
        "a: >\n  x\n  # t\n# c\nb: 1",
        "a: |2\n    x\n  # t\n# c\nb: 1",
        "a: |\n    x\n  # c\nb: 1",
        "a: !!str |\n  # t\n# c\nb: 1",
        "- !!str \"code:\n  # t\n  x\"\n# c\n- 1",
        "a: [don't,\n  # c\n  x]",
        "a: [ # x, 'y\n  # c\n  x]",
        "a: ['x', # it's\n  # c\n  y]",
        // Texts without quotes, on several lines.
        "a: one\n  'tis plain\n# c\nb: 1",
        "a: one,\n  {two\n# c\nb: 1",
        "a:\n  one\n  \"two\n# c\nb: 1",
        "- one\n  [two\n# c\n- 1",
    ])
    func realComments(yaml: String) {
        let preserver = YAMLCommentPreserver(yamlContent: yaml)
        #expect(preserver.comments.map { $0.line.trimmingCharacters(in: .whitespaces) } == ["# c"])
    }

    @Test("A text without quotes on several lines doesn't hide the comments below it")
    func afterAPlainText() {
        let output = "a: one\n  [two\n  'three\nb:\n  - x"
        #expect(saved("a: one [two 'three\n# One\nb:\n  # Two\n  - x", as: output)
            == "a: one\n  [two\n  'three\n# One\nb:\n  # Two\n  - x")
        #expect(saved("a: one\n  [two\n# One\nb:\n  # Two\n  - x", as: output)
            == "a: one\n  [two\n  'three\n# One\nb:\n  # Two\n  - x")
    }
}
