Feature: Saving a file

  `SafeFileWriter` saves the settings files of an app's users. People write these by hand and share them through git,
  so a save that damages one costs them work.

  A save puts the new text in a temporary file beside the old one, which then takes the old one's place in one step.
  Before that it makes a backup, a copy of the old file, unless the app says not to. The time is part of the backup's
  name, in seconds since 1970. Here the clock says 1000, unless a step says otherwise.

  Rule: A save leaves the new text and one backup, and nothing else

    Scenario: After a save, the file has the new text and the backup has the old one
      Given the file "settings.yml" with the text "old"
      When "new" is saved to "settings.yml"
      Then the save succeeds
      And the folder has:
        | name                     | holds |
        | settings.yml             | new   |
        | settings.yml.1000.backup | old   |

    Scenario: A save to a file that isn't there yet makes the file, and no backup
      Given an empty folder
      When "new" is saved to "settings.yml"
      Then the save succeeds
      And the folder has:
        | name         | holds |
        | settings.yml | new   |

    Scenario: A save without a backup leaves only the file
      Given the file "settings.yml" with the text "old"
      When "new" is saved to "settings.yml" without a backup
      Then the save succeeds
      And the folder has:
        | name         | holds |
        | settings.yml | new   |

  Rule: A save that fails leaves the old file as it was, and no temporary one

    Scenario: When the folder can't be written to, the save fails and the old text stays
      Given the file "project/settings.yml" with the text "old"
      And the folder "project" can't be written to
      When "new" is saved to "project/settings.yml"
      Then the save fails
      And the folder has:
        | name                 | holds    |
        | project              | a folder |
        | project/settings.yml | old      |

    Scenario: A save to a folder's name fails, and the folder keeps its files
      Given the file "settings/notes.txt" with the text "mine"
      When "new" is saved to "settings" without a backup
      Then the save fails
      And the folder has:
        | name               | holds    |
        | settings           | a folder |
        | settings/notes.txt | mine     |

    Scenario: A save into a folder that isn't there fails, and doesn't make the folder
      Given an empty folder
      When "new" is saved to "project/settings.yml"
      Then the save fails
      And the folder has nothing in it

    # A file is locked when Locked is ticked in Finder's Get Info window. The backup is made before the save finds out
    # that it can't replace the file, and it is locked too. Each new try adds another. Should a save that fails take its
    # backup away again?
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/16
    @undecided
    Scenario: A save over a locked file fails, and leaves a backup
      Given the file "settings.yml" with the text "old"
      And the file "settings.yml" is locked
      When "new" is saved to "settings.yml"
      Then the save fails
      And the folder has:
        | name                     | holds |
        | settings.yml             | old   |
        | settings.yml.1000.backup | old   |

    # An app shows this message to its user, who never saw a file of that name. Should it name settings.yml?
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/16
    @undecided
    Scenario: The error of a save into a folder that can't be written to names the temporary file
      Given the file "project/settings.yml" with the text "old"
      And the folder "project" can't be written to
      When "new" is saved to "project/settings.yml"
      Then the save fails, and its message names the file "settings.yml.(random).tmp"

  Rule: At every moment the file holds the whole old text or the whole new one

    Scenario: A program that keeps reading the file during 200 saves never finds it missing or half written
      Given a file of 20000 lines
      When another program keeps reading it while it is saved 200 times, each time with 20000 other lines
      Then that program always found a whole text

  Rule: When the file is a symbolic link, the save goes to the file that it leads to

    # Several projects can share one file this way. If the link became a plain file, this project would no longer
    # follow the shared one, and nobody would be told.
    Scenario: The link stays, the shared file has the new text, and the backup is beside the link
      Given the file "shared/team.yml" with the text "old"
      And "settings.yml" is a link to "shared/team.yml"
      When "new" is saved to "settings.yml"
      Then the save succeeds
      And the folder has:
        | name                     | holds                     |
        | settings.yml             | a link to shared/team.yml |
        | settings.yml.1000.backup | old                       |
        | shared                   | a folder                  |
        | shared/team.yml          | new                       |

    Scenario: A save through a link to a file that isn't there makes that file
      Given "settings.yml" is a link to "team.yml"
      When "new" is saved to "settings.yml"
      Then the save succeeds
      And the folder has:
        | name         | holds              |
        | settings.yml | a link to team.yml |
        | team.yml     | new                |

    Scenario: A save through links that lead to each other fails, and both stay
      Given "one.yml" is a link to "two.yml"
      And "two.yml" is a link to "one.yml"
      When "new" is saved to "one.yml"
      Then the save fails
      And the folder has:
        | name    | holds             |
        | one.yml | a link to two.yml |
        | two.yml | a link to one.yml |

  Rule: A file keeps its permissions

    Scenario Outline: A file whose permissions are <permissions> still has them after a save
      Given the file "settings.yml" with the text "old"
      And the permissions of "settings.yml" are <permissions>
      When "new" is saved to "settings.yml"
      Then the save succeeds
      And "settings.yml" holds "new"
      And the permissions of "settings.yml" are still <permissions>

      Examples: Only the owner may read it, a script, and one that is marked as read-only
        | permissions |
        | 600         |
        | 755         |
        | 444         |

  Rule: Backups are told apart by the second they were made in, and none is taken away

    Scenario: Two saves a second apart leave two backups
      Given the file "settings.yml" with the text "first"
      When "second" is saved to "settings.yml" at 1000
      And "third" is saved to "settings.yml" at 1001
      Then the folder has:
        | name                     | holds  |
        | settings.yml             | third  |
        | settings.yml.1000.backup | first  |
        | settings.yml.1001.backup | second |

    # The code's own documentation says this. It means that the text from before the first save is gone.
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/15
    Scenario: Two saves in the same second leave one backup, without the text from before the first save
      Given the file "settings.yml" with the text "first"
      When "second" is saved to "settings.yml" at 1000
      And "third" is saved to "settings.yml" at 1000
      Then the folder has:
        | name                     | holds  |
        | settings.yml             | third  |
        | settings.yml.1000.backup | second |
