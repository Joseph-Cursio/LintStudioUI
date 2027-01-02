Feature: Values that can't break an exported report

  An app exports what a linter found as a CSV file, for a spreadsheet, or as a web page. The findings hold code and file
  names, so they have characters that mean something in those files. `CSVEscaping` and `HTMLEscaping` write a value so
  that it stays one value.

  In the tables, \n is a line break and \r is a carriage return, the character that Windows puts before one.

  Rule: In a CSV file, a value with a comma, a quote or a line break is put in quotes

    Scenario: Commas, quotes and line breaks are quoted, and a quote in the value is written twice
      When these values are escaped for a CSV file:
        | too long, by 20      |
        | use "let"            |
        | first line\nsecond   |
        | "let", not "var"     |
      Then they are written as:
        | "too long, by 20"      |
        | "use ""let"""          |
        | "first line\nsecond"   |
        | """let"", not ""var""" |

    Scenario: A value with none of these is written as it is
      When these values are escaped for a CSV file:
        | line_length          |
        | Sources/My App.swift |
        | it's a 'let'         |
      Then they are written as:
        | line_length          |
        | Sources/My App.swift |
        | it's a 'let'         |

    # Today this value is written without quotes, so a spreadsheet starts a new row in the middle of it.
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/17
    @wip
    Scenario: A value with a Windows line break is put in quotes
      When these values are escaped for a CSV file:
        | first line\r\nsecond |
      Then they are written as:
        | "first line\r\nsecond" |

    # Some programs that read CSV files take a lone carriage return for the end of a row, as Python's csv module does.
    # Nothing says whether it counts as a line break here. Should such a value be in quotes?
    # https://github.com/Joseph-Cursio/LintStudioUI/issues/17
    @undecided
    Scenario: A value with a lone carriage return is not put in quotes
      When these values are escaped for a CSV file:
        | first\rsecond |
      Then they are written as:
        | first\rsecond |

  Rule: In a web page, the signs & < > and the double quote are replaced

    Scenario: Code is shown as text, and doesn't become part of the page
      When these values are escaped for a web page:
        | Array<Int> && x        |
        | <script>run()</script> |
        | use "let"              |
        | &amp; is a sign        |
      Then they are written as:
        | Array&lt;Int&gt; &amp;&amp; x      |
        | &lt;script&gt;run()&lt;/script&gt; |
        | use &quot;let&quot;                |
        | &amp;amp; is a sign                |

    # So a value may stand in an attribute only if that is in double quotes.
    Scenario: An apostrophe is left as it is
      When these values are escaped for a web page:
        | it's <b> |
      Then they are written as:
        | it's &lt;b&gt; |
