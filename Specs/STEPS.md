# Step vocabulary

Every phrase that the features in `Features/` may use, and what it means to a reader. Use one of these before you add another. A test fails when this list and the definitions differ, and when a phrase is in no feature.

The definitions are in `LintStudioCoreSpecs/CoreSteps.swift` and its extensions. They call the package as an app does. Each scenario that needs files has a temporary folder of its own, which goes when the scenario is over. Nothing outside it is written.

A phrase is literal text with the parameters `{int}`, `{word}` (anything up to a space) and `{string}` (in quotes, which the value leaves out), as in [any project that uses SwiftGherkin](https://github.com/Joseph-Cursio/SwiftGherkin#how-much-of-gherkin-it-reads).

## Files

| Phrase | Means |
|---|---|
| `an empty folder` | Nothing is in the scenario's folder yet. |
| `the file {string} with the text {string}` | The folder has this file, and the folders above it. The text is the second value and nothing else, without a line break at its end. |
| `{string} is a link to {string}` | A symbolic link that holds the second path, which is relative to the link. The file that it leads to need not exist. |
| `the permissions of {string} are {word}` | As `chmod` takes them, such as 644. |
| `the folder {string} can't be written to` | The user may read the folder, but not add, change or delete anything in it. |
| `the file {string} is locked` | As when Locked is ticked in Finder's Get Info window. |
| `the folder has:` | A table with everything in the scenario's folder, at any depth and sorted by name: its `name`, and what it `holds`, which is its text, *a folder* or *a link to* something. A file too many fails as well as one too few. |
| `the folder has nothing in it` | Not even a hidden file. |
| `{string} holds {string}` | The file's whole text. |
| `the permissions of {string} are still {word}` | As `chmod` takes them. |

## Saving

| Phrase | Means |
|---|---|
| `{string} is saved to {string}` | The app saves the first value as the whole text of the file, with a backup. The clock says 1000, which is 1000 seconds after the start of 1970. |
| `{string} is saved to {string} at {int}` | The same, with another time on the clock. The save has to succeed. |
| `{string} is saved to {string} without a backup` | The same, but the app asks for no backup. |
| `the save succeeds` | The app gets no error. |
| `the save fails` | The app gets an error. |
| `the save fails, and its message names the file {string}` | The message that the app can show has this name in it. `(random)` stands for the letters and digits that are new for every save. |
| `a file of {int} lines` | A file called settings.yml with the same line over and over. |
| `another program keeps reading it while it is saved {int} times, each time with {int} other lines` | The file is read again and again until the last save is over. All lines of a saved text are the same, and those of the next one are different, so a mixture would show. The reader is a second task of the test itself, which reads the file as another program would. |
| `that program always found a whole text` | It never found the file missing, cut short or mixed. It fails too if the program read less than twice. |

## Running a tool

A scenario has one tool. The app looks for it in one place, and its time limit is 40 s unless a step says otherwise. A run that hasn't ended after 60 s fails the scenario.

| Phrase | Means |
|---|---|
| `a tool with the script:` | The tool is called checker, and is a script for `/bin/sh` with these lines. |
| `a tool that prints each of its arguments on a line` | The same, with a script that does this. |
| `the app looks for the tool {string} where it isn't` | The tool has this name, and there is nothing in the place where the app looks. |
| `only the shell can find it` | The app knows no place to look in, and lets the shell look. |
| `the app lets the shell look too` | If the tool isn't where the app looks, `/bin/zsh` looks for it in the usual folders for commands. |
| `the app's advice is {string}` | The app passes this text as the message for a tool that isn't installed. |
| `the time limit is {int} s` | The app passes this limit. |
| `the app counts the exit codes {string} as a success` | The app passes these codes, separated by commas. |
| `the app runs it` | Without arguments or input. |
| `the app runs it with the arguments:` | A table with one argument in each row. |
| `the app runs it with {int} lines of input` | The app gives the tool this many lines, each with a different number in it. |
| `the app runs it in the folder {string}` | The tool runs there. |
| `the app runs it, and at once cancels the task that waits for it` | The app's task is cancelled as soon as it has been started. |
| `the run succeeds with exit code {int}` | The app gets a result, with this exit code. |
| `the result is a success` | The app gets a result. |
| `the result is a failure` | The app gets an error. |
| `the run fails with {string}` | The app gets an error, and this is the whole message that it can show. |
| `the run took less than {int} s` | Measured with a clock, from the moment that the app asks for the run until it has the answer. Only after `the app runs it`. |
| `it gives the output:` | All that the tool printed, with a line break after the last line. |
| `it gives the error output:` | The same, for what the tool printed on standard error. |
| `its output is its input` | The tool printed exactly what it was given. |
| `the tool is no longer running` | The process is gone within 10 s. The script has to write its number to a file called id, beside the script. |

## YAML comments

| Phrase | Means |
|---|---|
| `the old YAML:` | The file as it was, with its comments. |
| `its comments are put into:` | The text under the step is what an app would write, without comments. The comments of the old file are put into it. |
| `the result is:` | The whole new text. |
| `its top-level keys are, in order:` | A table with the keys of the old file that are not below another key. |

## Comparing two texts

| Phrase | Means |
|---|---|
| `the old text:` | The lines under the step, with no line break after the last one. |
| `the old text is empty` | It has no characters. |
| `the new text:` | As for the old text. |
| `the old text, with Windows line endings:` | The same, with a carriage return before every line break. |
| `the new text, with Windows line endings:` | The same. |
| `they are compared` | The app asks for the differences. |
| `the diff is:` | A table with every line of the diff: its `mark`, which is −, + or nothing, and the `line`. |
| `the diff is, with what is highlighted in brackets:` | The same, with `[` and `]` around the characters that are highlighted. |

## Reports

In the cells of a table, `\n` is a line break and `\r` is a carriage return.

| Phrase | Means |
|---|---|
| `these values are escaped for a CSV file:` | A table with one value in each row. |
| `these values are escaped for a web page:` | The same. |
| `they are written as:` | A table with each value as it goes into the file, in the same order. |
| `a report is made with:` | A table with the `title`, the `time`, the `body` and the `footer` that the app passes. Without the last one, the app leaves the footer to the package. |
| `the page has:` | A table with the five parts of the page that differ from report to report, as they are in its HTML. |

## Git

The scenario's folder is the repository. Steps that set it up run `/usr/bin/git`, and don't read anyone's own git settings.

| Phrase | Means |
|---|---|
| `a repository on the branch {string}, where {string} holds {string}` | A new repository with one commit, which has this file with this text. |
| `a repository on the branch {string}, where {string} holds {string}, not stored as UTF-8` | The same, but each character is stored in one byte, as in ISO Latin 1. |
| `its branch {string}, where {string} holds {string}` | A second branch, with a commit that changes the file. The first branch is checked out again afterwards. |
| `a single commit is checked out in it, not a branch` | As after `git checkout --detach`. |
| `the app asks for {string} on {string}` | The app asks for the file on the left as it is on the branch on the right. |
| `the app asks for {string} on {string}, in the folder {string}` | The same, but the app names this folder of the repository and not its top one. |
| `the app asks for the branches` | The app asks for the list of branches. |
| `the answer is {string}` | The whole text that the app gets. |
| `the answer is the list:` | A table with every entry of the list, in order. |
| `the answer is the error {string}` | The app gets an error, and this is the whole message that it can show. |
