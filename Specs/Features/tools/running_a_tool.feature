Feature: Running a command-line tool

  `CLIToolActor` runs a tool such as a linter or a formatter for an app, and gives the app what the tool printed. The
  app's user waits for that, so a run must always end: with the tool's answer, or with an error that the app can show.

  Most scenarios run a small script in place of a linter. Its name is checker, and STEPS.md says how it is found.

  Rule: A run gives back what the tool printed, or an error that says what went wrong

    Scenario: A tool that ends well gives back what it printed, and its warnings apart
      Given a tool with the script:
        """sh
        echo "2 files checked"
        echo "no settings found" >&2
        """
      When the app runs it
      Then the run succeeds with exit code 0
      And it gives the output:
        """
        2 files checked
        """
      And it gives the error output:
        """
        no settings found
        """

    Scenario: The error for a tool that isn't installed says so
      Given the app looks for the tool "checker" where it isn't
      When the app runs it
      Then the run fails with "checker not found."

    Scenario: The app's own advice takes the place of that error
      Given the app looks for the tool "checker" where it isn't
      And the app's advice is "Install checker with Homebrew."
      When the app runs it
      Then the run fails with "Install checker with Homebrew."

    Scenario: The error for a tool that fails has what the tool printed as its error output
      Given a tool with the script:
        """sh
        echo "3 files checked"
        echo "unknown option --fast" >&2
        exit 64
        """
      When the app runs it
      Then the run fails with "checker failed: unknown option --fast"

    Scenario: The error for a tool that fails without a word has its exit code
      Given a tool with the script:
        """sh
        exit 64
        """
      When the app runs it
      Then the run fails with "checker failed: exit code 64"

  Rule: A tool that reports problems hasn't failed

    # A linter's exit code says more than "it worked". SwiftLint ends with 2 when it found serious violations, and the
    # list that it printed is what the app wants.
    Scenario Outline: With the default settings, exit code <code> counts as <result>
      Given a tool with the script:
        """sh
        echo "line 1: too long"
        exit <code>
        """
      When the app runs it
      Then the result is <result>

      Examples: 0 and 2 are a success, and the codes beside them aren't
        | code | result    |
        | 0    | a success |
        | 1    | a failure |
        | 2    | a success |
        | 3    | a failure |

    Scenario: An app can say that only 0 and 1 are a success, as for SwiftFormat
      Given a tool with the script:
        """sh
        echo "line 1: too long"
        exit 1
        """
      And the app counts the exit codes "0, 1" as a success
      When the app runs it
      Then the run succeeds with exit code 1
      And it gives the output:
        """
        line 1: too long
        """

    # The signal's number, 2, is taken for an exit code, and 2 means "found serious violations". Every other signal
    # gives an error, but one that calls it an exit code. Should a tool that was stopped count as a failure?
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/18
    @undecided
    Scenario: A tool that is interrupted halfway counts as a success
      Given a tool with the script:
        """sh
        echo "1 of 2 files checked"
        kill -INT $$
        echo "2 of 2 files checked"
        """
      When the app runs it
      Then the run succeeds with exit code 2
      And it gives the output:
        """
        1 of 2 files checked
        """

  Rule: A run ends at its time limit at the latest

    Scenario: A tool that never ends is stopped at the time limit
      Given a tool with the script:
        """sh
        echo $$ > "$(dirname "$0")/id"
        exec sleep 60
        """
      And the time limit is 1 s
      When the app runs it
      Then the run fails with "checker command timed out after 1 seconds."
      And the run took less than 10 s
      And the tool is no longer running

    Scenario: A tool that ignores the request to stop is stopped all the same
      Given a tool with the script:
        """sh
        trap '' TERM
        echo $$ > "$(dirname "$0")/id"
        for second in $(seq 60); do sleep 1; done
        """
      And the time limit is 1 s
      When the app runs it
      Then the run fails with "checker command timed out after 1 seconds."
      And the run took less than 10 s
      And the tool is no longer running

    Scenario: A tool that is slow but within the time limit gives its answer
      Given a tool with the script:
        """sh
        sleep 1
        echo "done"
        """
      And the time limit is 20 s
      When the app runs it
      Then the run succeeds with exit code 0
      And it gives the output:
        """
        done
        """

    Scenario: A run goes on when the task that started it is cancelled
      Given a tool with the script:
        """sh
        sleep 1
        echo "done"
        """
      When the app runs it, and at once cancels the task that waits for it
      Then the run succeeds with exit code 0
      And it gives the output:
        """
        done
        """

  Rule: The input can be of any length, whether the tool reads it or not

    # The system holds only about 64 KB between two programs. If the app first wrote all the input and then read the
    # output, each would wait for the other, for ever.
    Scenario: A tool that prints all it reads gives back 80000 lines
      Given a tool with the script:
        """sh
        cat
        """
      When the app runs it with 80000 lines of input
      Then the run succeeds with exit code 0
      And its output is its input

    Scenario: A tool that ends without reading 80000 lines still gives its answer
      Given a tool with the script:
        """sh
        echo "nothing to check"
        """
      When the app runs it with 80000 lines of input
      Then the run succeeds with exit code 0
      And it gives the output:
        """
        nothing to check
        """

  Rule: The tool gets every argument as the app gave it

    Scenario: Spaces, quotes and signs reach a tool that the app finds itself
      Given a tool that prints each of its arguments on a line
      When the app runs it with the arguments:
        | My Project      |
        | R&D             |
        | $HOME           |
        | it's "fine"     |
        | *.swift; exit 3 |
      Then the run succeeds with exit code 0
      And it gives the output:
        """
        My Project
        R&D
        $HOME
        it's "fine"
        *.swift; exit 3
        """

    # A shell gives all of these a meaning of its own, unless they are quoted.
    Scenario: Spaces, quotes and signs also reach a tool that only the shell can find
      Given a tool that prints each of its arguments on a line
      And only the shell can find it
      When the app runs it with the arguments:
        | My Project      |
        | R&D             |
        | $HOME           |
        | it's "fine"     |
        | *.swift; exit 3 |
      Then the run succeeds with exit code 0
      And it gives the output:
        """
        My Project
        R&D
        $HOME
        it's "fine"
        *.swift; exit 3
        """

  Rule: The shell looks for a tool only if the app lets it

    Scenario: A tool that isn't where the app looks is found by the shell, if the app allows that
      Given the app looks for the tool "ls" where it isn't
      And the app lets the shell look too
      When the app runs it
      Then the result is a success

    Scenario: A tool that isn't where the app looks isn't found if the app doesn't allow it
      Given the app looks for the tool "ls" where it isn't
      When the app runs it
      Then the run fails with "ls not found."

    Scenario: A tool that the shell can't find either isn't found
      Given the app looks for the tool "no-such-checker" where it isn't
      And the app lets the shell look too
      When the app runs it
      Then the run fails with "no-such-checker not found."

  Rule: The tool runs in the folder that the app names

    # SwiftLint takes its settings from the folder it runs in.
    Scenario: A tool finds the settings file of the folder that it runs in
      Given a tool with the script:
        """sh
        echo "found $(cat settings.yml)"
        """
      And the file "project/settings.yml" with the text "line_length: 120"
      When the app runs it in the folder "project"
      Then the run succeeds with exit code 0
      And it gives the output:
        """
        found line_length: 120
        """

    Scenario: A tool that only the shell can find also runs in that folder
      Given a tool with the script:
        """sh
        echo "found $(cat settings.yml)"
        """
      And only the shell can find it
      And the file "project/settings.yml" with the text "line_length: 120"
      When the app runs it in the folder "project"
      Then the run succeeds with exit code 0
      And it gives the output:
        """
        found line_length: 120
        """
