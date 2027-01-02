Feature: Comments survive when a settings file is written anew

  An app that changes a setting reads the YAML file, changes a value and writes all of it again. A YAML reader throws
  comments away, and with them the reasons that a team wrote down. `YAMLCommentPreserver` notes the comments of the old
  text and puts them into the new one.

  The new text in each scenario is what an app would have written, without comments.

  Rule: A comment goes back above the key or list item that it stood above

    Scenario: A comment stays above its key when the value changes
      Given the old YAML:
        """yaml
        disabled_rules: [force_cast]
        # The printer cuts off the rest
        line_length: 120
        """
      When its comments are put into:
        """yaml
        disabled_rules: [force_cast]
        line_length: 100
        """
      Then the result is:
        """yaml
        disabled_rules: [force_cast]
        # The printer cuts off the rest
        line_length: 100
        """

    Scenario: A comment of two lines keeps their order
      Given the old YAML:
        """yaml
        # The printer cuts off the rest.
        # Ask the team before you change this.
        line_length: 120
        """
      When its comments are put into:
        """yaml
        line_length: 100
        """
      Then the result is:
        """yaml
        # The printer cuts off the rest.
        # Ask the team before you change this.
        line_length: 100
        """

    Scenario: Comments move with their list items when the list is sorted
      Given the old YAML:
        """yaml
        disabled_rules:
          # Old code is full of them
          - todo
          # Only in tests
          - force_cast
        """
      When its comments are put into:
        """yaml
        disabled_rules:
          - force_cast
          - todo
        """
      Then the result is:
        """yaml
        disabled_rules:
          # Only in tests
          - force_cast
          # Old code is full of them
          - todo
        """

    Scenario: A comment is indented like its key, even if the new text indents less
      Given the old YAML:
        """yaml
        line_length:
            # Nobody reads this far
            error: 200
        """
      When its comments are put into:
        """yaml
        line_length:
          error: 250
        """
      Then the result is:
        """yaml
        line_length:
          # Nobody reads this far
          error: 250
        """

    Scenario: A file without comments gets none
      Given the old YAML:
        """yaml
        line_length: 120
        """
      When its comments are put into:
        """yaml
        line_length: 100
        """
      Then the result is:
        """yaml
        line_length: 100
        """

  Rule: A comment goes when its key or item has gone

    Scenario: The comment of a key that was taken out goes too, and the next key's stays
      Given the old YAML:
        """yaml
        # Rules we never want
        disabled_rules: [force_cast]
        # The printer cuts off the rest
        line_length: 120
        """
      When its comments are put into:
        """yaml
        line_length: 100
        """
      Then the result is:
        """yaml
        # The printer cuts off the rest
        line_length: 100
        """

    Scenario: A comment doesn't move to a key of the same name in another place
      Given the old YAML:
        """yaml
        line_length:
          # Nobody reads this far
          error: 200
        file_length:
          error: 900
        """
      When its comments are put into:
        """yaml
        file_length:
          error: 900
        """
      Then the result is:
        """yaml
        file_length:
          error: 900
        """

  Rule: Only a comment on a line of its own, with a key or item below it, is kept

    # The code's own documentation says so. People do write comments in these two places, and lose them.
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/22
    Scenario: A comment after a value, and one at the end of the file, are lost
      Given the old YAML:
        """yaml
        # Agreed in May
        line_length: 120 # The printer cuts off the rest
        file_length: 400
        # Add type_body_length when the old code is gone
        """
      When its comments are put into:
        """yaml
        line_length: 100
        file_length: 400
        """
      Then the result is:
        """yaml
        # Agreed in May
        line_length: 100
        file_length: 400
        """

  Rule: A value that is a text of several lines stays as it is

    # A custom rule's pattern can be written like this. A line of it that starts with # belongs to the pattern, and the
    # rule would find nothing if that line were there twice, or if a comment became part of the pattern.
    Scenario: A line of a text that starts with # isn't taken for a comment, and the comment below it stays outside
      Given the old YAML:
        """yaml
        pattern: |-
            foo
            # bar
        # Ask the team before you change this
        severity: error
        """
      When its comments are put into:
        """yaml
        pattern: |-
          foo
          # bar
        severity: warning
        """
      Then the result is:
        """yaml
        pattern: |-
          foo
          # bar
        # Ask the team before you change this
        severity: warning
        """

    Scenario: A comment that was indented below a text doesn't become part of it when the new text indents less
      Given the old YAML:
        """yaml
        no_foo:
            pattern: |-
                foo
            # Ask the team before you change this
        strict: true
        """
      When its comments are put into:
        """yaml
        no_foo:
          pattern: |-
            foo
        strict: true
        """
      Then the result is:
        """yaml
        no_foo:
          pattern: |-
            foo
        # Ask the team before you change this
        strict: true
        """

  Rule: The order of the top-level keys is known, so that an app can write them in the same order

    Scenario: The keys are given in the order of the file, without those below them
      Given the old YAML:
        """yaml
        line_length:
          error: 200
        # Rules we never want
        disabled_rules:
          - force_cast
        excluded: [Pods]
        """
      Then its top-level keys are, in order:
        | line_length    |
        | disabled_rules |
        | excluded       |
