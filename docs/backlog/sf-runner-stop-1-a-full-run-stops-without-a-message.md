# SF-RUNNER-STOP-1: a full test run sometimes stops during the analyzer with no message

**OPEN.** Filed 2026-11-29 by the build session. Kind: code.

> **Open board** | Open work | 20 | **SF-RUNNER-STOP-1** | **A full test run can stop during the analyzer and print nothing** |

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

Three full runs on the owner's PC stopped in the analyzer step on
2026-12-10, before any Pester test ran. Each said "Object reference not set
to an instance of an object" at the `Invoke-ScriptAnalyzer` call of
`tools/Invoke-SfTests.ps1`.

- The branch of SF-OWNER-DECISIONS-1: one stop. The next run was green.
  No other suite ran at that time.
- The branch of SF-PC-BUILDER-GH-DENIED-1: two stops in a row. A reviewer
  agent read the same worktree at that time, and may have run tests.

- The same branch: a third stop, with no other suite and no agent at that
  time. `Invoke-ScriptAnalyzer` on `src` and on `tools`, twice each in the
  same PowerShell, then gave 0 errors and no stop.
- The same commit then passed the full suite in a new process
  (`pwsh -NoProfile -NonInteractive -File ./tools/Invoke-SfTests.ps1`).
  Each run that stopped was started with `./tools/Invoke-SfTests.ps1` in a
  PowerShell that had already run other commands.

So a stop also came with no other suite at the same time. A run in a new
process passed each time it was tried. The cause is still not known.