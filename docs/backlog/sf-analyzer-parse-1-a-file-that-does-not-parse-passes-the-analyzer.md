# SF-ANALYZER-PARSE-1: a script file that does not parse passes the analyzer stage

**DONE 2026-12-24.** PR: fix/sf-runner-stop-1-stopped-analyzer-fails-the-run. Filed 2026-12-24 by SF-RUNNER-STOP-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ANALYZER-PARSE-1** | 2026-12-24. **A script file with a syntax error fails the analyzer stage of the test run** |

## What is wrong

`PSScriptAnalyzerSettings.psd1` asks for the severities Error and Warning. The
analyzer gives a syntax error the severity ParseError, and it leaves that
severity out when the settings do not name it (measured on 1.25.0 on
2026-12-24 with a file that holds `function Get-X { if ( }`: no finding with
the settings file, one ParseError without it).

`tools/Invoke-SfTests.ps1` also counts only the severity Error. So a file in
`tools/` that PowerShell cannot read passes the stage as clean, unless a test
runs that file.

## What it must prove

- The runner fails on a file in `src/` or `tools/` that does not parse, and
  names the file and the line. A test runs the runner on a planted file.
- The message says that the error is in the code, not that the analyzer
  stopped.
- A mutation check for the settings line and one for the count.

## Done (2026-12-24)

SF-RUNNER-STOP-1 closed it in its own branch: the review of that item found
that a file the analyzer cannot read passed as clean, and the same line of the
settings file shows both.

- `PSScriptAnalyzerSettings.psd1` asks for the severity ParseError.
- `tools/Invoke-SfTests.ps1` counts a ParseError as an error in the code. The
  table names the file and the line.
- One test in `tests/unit/RunnerAnalyzer.Tests.ps1` runs the runner and the real
  analyzer on a planted file.
- Mutation checks: 2 applied, 2 caught (the settings line and the count).
