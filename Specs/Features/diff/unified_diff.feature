Feature: Showing what changed between two texts

  Before an app saves a file, it can show its user what would change. `UnifiedDiffEngine` compares the old text with the
  new one, line by line, and the package's views draw the result.

  In the tables, − marks a line that only the old text has, + marks one that only the new text has, and a line of both
  has no mark.

  Rule: Every line of both texts is shown, in order, and marked if only one of them has it

    Scenario: A changed line is shown as it was and as it is now, between the lines that stay
      Given the old text:
        """
        disabled_rules: [todo]
        line_length: 120
        strict: true
        """
      And the new text:
        """
        disabled_rules: [todo]
        line_length: 100
        strict: true
        """
      When they are compared
      Then the diff is:
        | mark | line                   |
        |      | disabled_rules: [todo] |
        | −    | line_length: 120       |
        | +    | line_length: 100       |
        |      | strict: true           |

    Scenario: A line that was added and one that was taken out are marked where they stood
      Given the old text:
        """
        line_length: 120
        strict: true
        file_length: 400
        """
      And the new text:
        """
        excluded: [Pods]
        line_length: 120
        file_length: 400
        """
      When they are compared
      Then the diff is:
        | mark | line             |
        | +    | excluded: [Pods] |
        |      | line_length: 120 |
        | −    | strict: true     |
        |      | file_length: 400 |

    Scenario: Two equal texts have no marks
      Given the old text:
        """
        line_length: 120
        strict: true
        """
      And the new text:
        """
        line_length: 120
        strict: true
        """
      When they are compared
      Then the diff is:
        | mark | line             |
        |      | line_length: 120 |
        |      | strict: true     |

  Rule: In a changed line, only the characters that differ are highlighted

    Scenario: The one digit that differs is highlighted in both lines
      Given the old text:
        """
        line_length: 120
        """
      And the new text:
        """
        line_length: 130
        """
      When they are compared
      Then the diff is, with what is highlighted in brackets:
        | mark | line               |
        | −    | line_length: 1[2]0 |
        | +    | line_length: 1[3]0 |

    Scenario: A new line that has no old one to compare it with is not highlighted
      Given the old text:
        """
        line_length: 120
        """
      And the new text:
        """
        line_length: 130
        strict: true
        """
      When they are compared
      Then the diff is, with what is highlighted in brackets:
        | mark | line               |
        | −    | line_length: 1[2]0 |
        | +    | line_length: 1[3]0 |
        | +    | strict: true       |

  Rule: The diff has no line that neither text has

    # Windows ends a line with two characters, and today each of them counts as the end of a line. So an empty line
    # follows every line.
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/20
    @wip
    Scenario: Texts with Windows line endings get no empty lines between their lines
      Given the old text, with Windows line endings:
        """
        line_length: 120
        strict: true
        """
      And the new text, with Windows line endings:
        """
        line_length: 100
        strict: true
        """
      When they are compared
      Then the diff is:
        | mark | line             |
        | −    | line_length: 120 |
        | +    | line_length: 100 |
        |      | strict: true     |

    # An app compares with an empty text when there is no file yet. Today the diff starts with an empty line that is
    # marked as taken out. Nothing says what an empty text should count as: no line, or one empty line?
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/20
    @undecided
    Scenario: A new text that is compared with an empty one takes the place of one empty line
      Given the old text is empty
      And the new text:
        """
        line_length: 120
        """
      When they are compared
      Then the diff is:
        | mark | line             |
        | −    |                  |
        | +    | line_length: 120 |
