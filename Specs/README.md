# Specs: living documentation

What LintStudioUI does for the apps that use it, written as scenarios that run as tests, so that it can't quietly become wrong. **The two promises that matter most hold in every scenario:** a save never damages the file, and a run of a tool always ends. What falls short is around them. The most serious is that [two saves in the same second](#what-to-work-on-next) leave no backup of the original file.

**Status: executed by `swift test`.** Every scenario is a test case of the `LintStudioCoreSpecs` target. To run only these:

```
swift test --filter '^LintStudioCoreSpecs\.'
```

A run that passes reports a few known issues. They are the scenarios tagged `@wip`.

## Outcomes

LintStudioUI is for developers of Mac apps around a linter or formatter, who don't want to write the risky parts again in each app. Below is what they should be able to do with it, which features show it, and what falls short. Each feature is listed once, under the outcome that it mainly serves.

- A **gap** is something that the [README](../README.md) or the code's own documentation promises and no scenario shows. It may have unit tests.
- A **mismatch** is something that they promise and the package doesn't do.
- **Not met** is where the package does what they say, and that isn't enough.
- An **open question** is one that nobody has decided yet.

These were found on 1 January 2027, by reading the code and the open issues and by trying each claim with a small program, on macOS 27.4 with Swift 6.4.4. Where something was only read, it says so.

### What to work on next

The most serious first, as judged from this page on 1 January 2027. The order is a suggestion. The first two lose something that a user wrote, and the next three show something false.

1. **Two quick saves leave no backup of the original file.** An app's user who changes two settings within a second can't go back to what they had. Both saves name their backup after the same second, and the later one replaces the earlier. *Fix, small: one function picks the name.* [Issue 15](https://github.com/Joseph-Cursio/LintStudioUI/issues/15), outcome 1.
2. **A comment after a value is lost when a setting is saved,** and so is one at the end of the file. The code's documentation says so, but the app's user isn't told. *Decision first:* should a comment after a value stay when that value changes? *Medium: the code that reads the lines and the code that writes them both change.* [Issue 22](https://github.com/Joseph-Cursio/LintStudioUI/issues/22), outcome 3.
3. **A value with a Windows line break splits a row of an exported CSV file in two.** The person who opens the report sees values in the wrong columns. *Fix, small: two functions.* [Issue 17](https://github.com/Joseph-Cursio/LintStudioUI/issues/17), outcome 5.
4. **The diff of a file with Windows line endings shows an empty line after every line.** *Fix, small: one function splits the texts into lines.* [Issue 20](https://github.com/Joseph-Cursio/LintStudioUI/issues/20), outcome 4.
5. **For a project in a subfolder of its repository, another branch's file can be the wrong one.** An app would compare the project with the settings at the top of the repository, and nothing says so. SwiftLintRuleStudio [had this fault](https://github.com/Joseph-Cursio/SwiftLintRuleStudio/issues/291) and now reads branches with code of its own, so this is about the next app. *Decision first:* should a path be read from the folder that the app names? *Small: one line makes the path.* [Issue 23](https://github.com/Joseph-Cursio/LintStudioUI/issues/23), outcome 6.

### 1. When my app saves a settings file, its user never loses what was in it

- **Features:** [saving](Features/files/saving.feature).
- **Not met:**
  - Two saves in the same second [leave one backup](https://github.com/Joseph-Cursio/LintStudioUI/issues/15), without the text from before the first. Saves of one file that run at the same time can also fail, mostly because they make the same backup: of 200 at once, between 87 and 158 did, in six runs. Without backups, 7 to 15 did, in five runs. The file itself was always whole.
  - Old backups are never removed, and they lie beside the user's file. Keeping them elsewhere, with a limit, is part of [issue 12](https://github.com/Joseph-Cursio/LintStudioUI/issues/12).
- **Open questions:** should a failed save over a locked file [take its backup away again](https://github.com/Joseph-Cursio/LintStudioUI/issues/16)? Should the error of a failed save name the user's file, and not the temporary one?
- **Gaps:**
  - a file keeps its [access control list and extended attributes](../Sources/LintStudioCore/FileIO/SafeFileWriter.swift), such as Finder's tags. Unit tests show this.
  - a crash or a power cut in the middle of a save leaves the old file or the new one. This was only read in the code. The scenario shows that someone who reads the file during the saves never finds anything else.

### 2. My app can run a tool, and always gets an answer or a clear error

- **Features:** [running_a_tool](Features/tools/running_a_tool.feature).
- **Not met:**
  - If a tool prints even one character that isn't stored as UTF-8, `stdoutString` [is empty](https://github.com/Joseph-Cursio/LintStudioUI/issues/19), though `stdout` has all of it. So a run with findings can look like one without.
  - Cancelling the task that waits for a run [doesn't stop the tool](../Sources/LintStudioCore/CLI/CLIToolActor.swift). So an app's Cancel button can't end a run before its time limit, which is 5 minutes unless the app sets another.
  - A program that the tool had started goes on after the time limit if it ignores the request to stop, as the notes of version 1.5.2 say.
- **Open question:** should a tool that was [stopped by a signal](https://github.com/Joseph-Cursio/LintStudioUI/issues/18) count as a failure? Today one that is interrupted counts as a success, with half its output, and one that crashes is said to have ended with "exit code 11".
- **Gap:** many runs at the same time, and the programs that a stopped tool had started. Unit tests show both.

### 3. Changing a setting keeps the comments that people wrote

- **Features:** [comment_preservation](Features/yaml/comment_preservation.feature).
- **Not met:** a comment after a value, and one at the end of the file, [are lost](https://github.com/Joseph-Cursio/LintStudioUI/issues/22).
- [Issue 8](https://github.com/Joseph-Cursio/LintStudioUI/issues/8), about comments that end up inside a text, is still open, but its example no longer breaks the text. Two scenarios show that.

### 4. I can show my user what would change before they agree to it

- **Features:** [unified_diff](Features/diff/unified_diff.feature), with one unfinished scenario.
- **Mismatch:** texts with Windows line endings [get an empty line after every line](https://github.com/Joseph-Cursio/LintStudioUI/issues/20), though the diff is said to go line by line.
- **Open question:** should an empty text count as [one empty line](https://github.com/Joseph-Cursio/LintStudioUI/issues/20)? Today the diff for a new file starts with one that is marked as taken out.
- It is made for settings files. Comparing two texts of 1,000 lines took 3 ms, and two of 10,000 lines 0.3 s and more than 800 MB of memory. This was measured on one Mac, as the best of three runs of a release build with made-up text. It happens on the main actor, so the app's windows wait for it.

### 5. I can export a report, and nothing in it can break it

- **Features:** [escaping](Features/export/escaping.feature), with one unfinished scenario, and [html_report](Features/export/html_report.feature).
- **Mismatch:** a value with a Windows line break is [not put in quotes](https://github.com/Joseph-Cursio/LintStudioUI/issues/17) in a CSV file, though one with a line break should be. The same goes for a comma or a quote with an accent added to it, which hardly ever happens.
- **Open question:** should a value with a lone carriage return [be in quotes](https://github.com/Joseph-Cursio/LintStudioUI/issues/17)?
- **Not met:** an app that passes no footer makes reports that say "Generated by SwiftLint Rule Studio".

### 6. I can read settings from another git branch without touching the user's files

- **Features:** [other_branches](Features/git/other_branches.feature), with one unfinished scenario.
- **Mismatch:** when a single commit is checked out, and no branch, the list of branches [starts with an entry that is no branch](https://github.com/Joseph-Cursio/LintStudioUI/issues/21).
- **Not met:** for a project in a subfolder of its repository, the app gets the file of that name [from the top of the repository](https://github.com/Joseph-Cursio/LintStudioUI/issues/23), or an error that it isn't there.
- **Open question:** should the app get an error for a file [that isn't stored as UTF-8](https://github.com/Joseph-Cursio/LintStudioUI/issues/19)? Today it gets an empty text, and an empty diff.
- **Gap:** the name of the current branch, the list of tags, and what changed in a file between two branches. Unit tests show all three.

### 7. My app doesn't repeat work that it has already done

- **Features:** none.
- **Gap:** [only the files that changed are looked at again](../README.md#look-again-only-at-files-that-changed), and results are still there when the app is opened the next time. Both were tried and worked, and have unit tests.

### 8. My app has the same badges, cards and diffs as its sister apps, and I don't draw them again

- **Features:** none, on purpose. What the views look like is better checked in the apps.

### 9. I can add the package and keep it up to date without trouble

- **Features:** none. [The README's steps](../README.md#adding-it) and its examples were tried with version 1.5.2, and worked. An app gets no other package with it: that was tried with this version of the repository.
- **Not met:**
  - Nothing runs the tests when someone opens a pull request.
  - The repository has no license, so nobody else can be sure that they may use it.
- **Gap:** it should work with Swift 6.2, and only 6.4.4 was tried.

## Reading a feature

- A `Rule:` groups the scenarios that show one rule.
- `@wip` marks a scenario that says what should happen and doesn't yet. Its failure is a known issue, and once it passes, the test fails until the tag is taken off.
- `@undecided` marks a scenario that says what happens today, when nobody has decided whether it should. It runs like any other.

The comment above a tag says more and links to the issue. To list them all:

```
grep -rn -B1 -A1 -E '@(wip|undecided)$' Specs/Features
```

## Layout

| Path | Holds |
|---|---|
| `Features/` | The features, in a folder for each part of the package |
| [STEPS.md](STEPS.md) | The phrases that a feature may use, and what each one means |
| `LintStudioCoreSpecs/` | The test target: the definitions of the steps, and the tests that run every feature |

A new feature goes under its outcome above. A test fails if it is missing there, and another if a tag has no link to an issue.

The features run with [SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin). Only the test target uses it, so an app that depends on this package doesn't get it.

## What has no scenario

- The views, and the colours of a diff.
- The protocols for rules, categories, severities and findings. They only say what an app's own types need to have.
- How a list in brackets, a key in quotes and other rarer forms of YAML keep their comments. The unit tests have those.
