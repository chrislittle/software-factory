# SF-RUNNER-STOP-1: a full test run sometimes stops during the analyzer with no message

**DONE 2026-12-24.** PR: fix/sf-runner-stop-1-stopped-analyzer-fails-the-run. Filed 2026-11-29 by the build session. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RUNNER-STOP-1** | 2026-12-24. **An analyzer that does not finish fails the test run and prints its own error** |

## What is wrong

Three builders on 2026-11-29 (SF-GUARD-1, SF-REGISTRY-1 and another full run)
saw `tools/Invoke-SfTests.ps1` stop after it printed "PSScriptAnalyzer..."
with no error line; one saw "parameter 'Function' not found" once. A second run
in a fresh PowerShell passed each time. A run that stops with no message
breaks hard rule 13 if anything reads its silence as a pass.

## What it must prove

- The cause, measured: a reproduction, or the analyzer's own error kept and
  printed (for example the runner catches every analyzer error and prints it,
  and an analyzer stage that ends without a result fails the run with a
  message).
- A test that a stopped or empty analyzer stage fails the run and says why.
## Found again 2026-12-05

SF-JOB-FACTS-1 measured it again on the owner's PC. Other agents ran test
suites in other worktrees at the same time.

- Three of six full suite runs of one branch stopped in the analyzer step,
  before any Pester test ran.
- Two runs said "Object reference not set to an instance of an object".
  One run said "A parameter cannot be found that matches parameter name
  'Function'".
- The next run of the same commit was clean each time.
- Five runs of the analyzer alone were clean (0 errors). Three of them
  loaded Pester first, as the runner does.

So the runner reports a failure that no code caused, and a builder runs the
suite again by hand. The cause is still not known: the analyzer's own state,
or a run beside another session. When the analyzer throws, the runner must
say that the analyzer crashed, by name, and not that the code has an
analyzer error. A Pester test with a stand-in that throws proves it, with a
mutation check for each new rule.

## Found again 2026-12-08

Two branches saw it on the owner's PC on 2026-12-08: the branch of
SF-PC-BUILDER-GH-DENIED-1 (`fix/sf-pc-builder-gh-denied-1-denial-report`)
and the branch of SF-PC-WORKER-CLEAN-ENV-1. Other agents ran test suites in
other worktrees at the same time.

- The full suite stopped in the analyzer step, before any Pester test ran.
- The error was "Invoke-ScriptAnalyzer: A parameter cannot be found that
  matches parameter name 'Function'", at the `Invoke-ScriptAnalyzer` call
  of `tools/Invoke-SfTests.ps1`.
- The next full run of the same commit was green.
- Two reviewers ran the suite again and could not repeat it.

The cause is still not known.

## Found again 2026-12-10

Four full runs on the owner's PC stopped in the analyzer step on
2026-12-10, before any Pester test ran. Each said "Object reference not set
to an instance of an object" at the `Invoke-ScriptAnalyzer` call of
`tools/Invoke-SfTests.ps1`.

- The branch of SF-OWNER-DECISIONS-1: one stop. The next run was green.
  No other suite ran at that time.
- The branch of SF-PC-BUILDER-GH-DENIED-1: two stops in a row. A reviewer
  agent ran test files in the same worktree at that time.
- The same branch: a third stop on that branch, with no other suite and no
  agent at that time. `Invoke-ScriptAnalyzer` on `src` and on `tools`, twice each in the
  same PowerShell, then gave 0 errors and no stop.
- The same commit then passed the full suite in a new process
  (`pwsh -NoProfile -NonInteractive -File ./tools/Invoke-SfTests.ps1`).
  Each run that stopped was started with `./tools/Invoke-SfTests.ps1` in a
  PowerShell that had already run other commands.

So a stop also came with no other suite at the same time. The one run in a
new process on 2026-12-10 passed. The cause is still not known.

## Done (2026-12-24)

**The likely cause of "Object reference not set to an instance of an
object".** A defect of PSScriptAnalyzer 1.25.0 with PowerShell gives the same
error, and a stress reproduced it. No stopped run was measured.

- Two rules of the analyzer run at the same time and read the exported
  functions of a file (`GetExportedFunction` in `Engine/Helper.cs`, tag
  1.25.0). For each parameter name of an `Export-ModuleMember` call, that
  code calls `CommandInfo.ResolveParameter` of PowerShell. The source was read
  on 2026-12-24 at
  https://raw.githubusercontent.com/PowerShell/PSScriptAnalyzer/1.25.0/Engine/Helper.cs
- One line in `src/` and `tools/` had such a name:
  `Export-ModuleMember -Function $sfLoadPublicNames` in `SoftwareFactory.psm1`.
- A public report has the same error with a stack through the same two
  functions, one time on version 1.25.0:
  https://github.com/PowerShell/PSScriptAnalyzer/issues/1351 (open). A
  proposed change names two callers at the same time as the reason:
  https://github.com/PowerShell/PSScriptAnalyzer/pull/2304 (open). Both pages
  were read on 2026-12-24 as a summary that a page reader made, not word for
  word.
- Measured on Linux on 2026-12-24 (PowerShell 7.5.4): a stress called the
  analyzer's own `GetExportedFunction` on our real file from 4 threads, while
  4 more threads looked up commands. Two runs of 25 seconds gave the error 50
  and 45 times. The same file without the name gave 0 in two runs, with more
  calls.

**What is not measured.**

- The plain analyzer did not stop once on Linux: 295 runs on `src` and
  `tools` in four processes at the same time, two of them after other
  commands, and 59 runs on the one file in new processes.
- The message "A parameter cannot be found that matches parameter name
  'Function'" was not reproduced as a random stop. A wrong parameter name in a
  planted file gave the same message from the same call, and our one line used
  the name `Function`. So the same cause is possible, not proven.
- No run on the owner's PC has the fix yet.
- What ended the first runs with no error line is not known. One way is
  measured: a `break` inside the analyzer ended the old runner with exit code
  0, and the only line was "PSScriptAnalyzer...".

**What changed.**

- `SoftwareFactory.psm1` gives `Export-ModuleMember` no parameter name. The
  analyzer then no longer makes the one call that is known to fail. A test refuses such a name
  in `src/` and `tools/`.
- `tools/Invoke-SfTests.ps1` prints the analyzer's own error, its id, its file
  and its stack, and says that it is not an error in the code. A warning of
  the analyzer stops the run too. It writes one, and leaves the file out, when
  the parser throws on a file (`AnalyzeFile` in `Engine/ScriptAnalyzer.cs`).
- The runner lists the files first and compares their full paths with the
  files that the analyzer says it started. A file with no result fails the run
  by name.
- The analyzer names a file as started before it reads it. A file that it
  cannot read gives a parse error with the id `FileReadError`. The settings
  file now asks for that severity, and the runner fails with the name of the
  file and the reason.
- The same line in the settings shows a syntax error, so the runner now fails
  on one and names its line. That closes SF-ANALYZER-PARSE-1.
- An `exit` inside the analyzer fails the run with a message.
- There is no retry. A second try would hide a stop.
- The table of analyzer errors was empty when no terminal was there, so the
  run did not name the error. It now has a fixed width.

**Tests.** `tests/unit/RunnerAnalyzer.Tests.ps1`, 22 tests. They run the runner
itself in a child process, on a small repository, with a stand-in analyzer
and with the real one.

**Mutation checks.** 30 applied, 30 caught, all run again on the code after the
review, with a green run first. They break: the crash branch, each printed fact
of the error, a written error, a warning, the files with no result, each file
extension, the list of `tools`, the started files, the full path, the file
that could not be read, its reason and its name, the silent end, each exit
code, the code error, the syntax error, the settings line, the table width,
the verbose lines, the place of the list, and the name in the module.

**Independent review of commit 11ab9ea: FIX FIRST.** Each finding was checked by
a run before the fix.

- High: a file that the analyzer could not read passed as clean, with exit code
  0. Fixed. The real analyzer runs on a file that another program holds, and
  on a link to a file that is not there.
- Medium: an error while the runner listed the files was lost, and the message
  blamed the analyzer. Fixed. The list is made before the analyzer stage
  starts, and a test sees the true error.
- Low: this section gave the cause as certain. Corrected above.
- Note: `src/x/src/A.ps1` counted as `src/A.ps1` too. Fixed with the full path.
- Note: the report of the analyzer had no address. Added above.
- Three new kinds of defect are in the review-traps skill.

**Filed.** SF-ANALYZER-PARSE-1, which this branch also closes.
