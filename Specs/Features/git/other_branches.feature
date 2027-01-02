Feature: Reading files from other branches

  `GitServiceActor` lets an app compare the settings of two branches. It asks git for a file as it is on another branch,
  and leaves the files that the user is working on alone. Each scenario makes a small repository of its own.

  Rule: A file is given as the other branch has it

    Scenario: The other branch's text is given, and the file that is being worked on stays
      Given a repository on the branch "main", where "settings.yml" holds "line_length: 120"
      And its branch "strict", where "settings.yml" holds "line_length: 80"
      When the app asks for "settings.yml" on "strict"
      Then the answer is "line_length: 80"
      And "settings.yml" holds "line_length: 120"

    Scenario: The error for a file that the branch doesn't have names both
      Given a repository on the branch "main", where "settings.yml" holds "line_length: 120"
      When the app asks for "missing.yml" on "main"
      Then the answer is the error "File 'missing.yml' not found on branch 'main'."

    Scenario: The error for a folder that is in no repository says so
      Given the file "settings.yml" with the text "line_length: 120"
      When the app asks for "settings.yml" on "main"
      Then the answer is the error "The specified directory is not a git repository."

    Scenario: A file with an accent in it is given as it is
      Given a repository on the branch "main", where "settings.yml" holds "# café"
      When the app asks for "settings.yml" on "main"
      Then the answer is "# café"

    # Files from old editors can be stored like this. An app can't tell the answer from that for an empty file, so it
    # would show that every line is new. Should the app get an error?
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/19
    @undecided
    Scenario: A file whose accent isn't stored as UTF-8 is given as an empty one
      Given a repository on the branch "main", where "settings.yml" holds "# café", not stored as UTF-8
      When the app asks for "settings.yml" on "main"
      Then the answer is ""

    # A project can be one of several in a repository. Git reads the path from the top of the repository, whatever folder
    # the app names, so the project gets another project's settings. Without a file of that name at the top, the error
    # says that it isn't there. Should the path be read from the folder?
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/23
    @undecided
    Scenario: In a subfolder of the repository, the file at the top is given and not the subfolder's own
      Given a repository on the branch "main", where "project/settings.yml" holds "line_length: 80"
      And its branch "strict", where "settings.yml" holds "line_length: 120"
      When the app asks for "settings.yml" on "strict", in the folder "project"
      Then the answer is "line_length: 120"

  Rule: The list of branches has the branches, and nothing else

    Scenario: All branches are listed, by name
      Given a repository on the branch "main", where "settings.yml" holds "line_length: 120"
      And its branch "strict", where "settings.yml" holds "line_length: 80"
      When the app asks for the branches
      Then the answer is the list:
        | main   |
        | strict |

    # People do this to look at an old version. Today the list starts with "(HEAD detached at …)", which is no branch.
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/21
    @wip
    Scenario: With a single commit checked out, and no branch, the list still has only the branches
      Given a repository on the branch "main", where "settings.yml" holds "line_length: 120"
      And a single commit is checked out in it, not a branch
      When the app asks for the branches
      Then the answer is the list:
        | main |
