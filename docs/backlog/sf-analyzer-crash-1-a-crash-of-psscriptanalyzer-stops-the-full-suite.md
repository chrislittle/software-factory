# SF-ANALYZER-CRASH-1: a crash of PSScriptAnalyzer stops the full suite with no test run

**OPEN.** Filed 2026-12-05 by SF-JOB-FACTS-1. Kind: code.

> **Open board** | Open work | 120 | **SF-ANALYZER-CRASH-1** | **The full suite sometimes stops in its first step: PSScriptAnalyzer throws, and no test runs** |

## What is wrong

`tools/Invoke-SfTests.ps1` runs `Invoke-ScriptAnalyzer -Recurse` over
`src` and `tools` before Pester. Measured 2026-12-05 on the owner's PC,
while other agents ran test suites in other worktrees: three of six full
suite runs of one branch stopped in that step. Two said "Object reference
not set to an instance of an object", and one said "A parameter cannot be
found that matches parameter name 'Function'". The next run of the same commit, and
five runs of the analyzer alone (three with Pester loaded first, as the
runner does), were clean (0 errors).

So the runner reports a failure that no code caused, and no test ran. A
builder then runs the suite again by hand. The cause is not known: the
analyzer's own state, or a run beside another session.

## What it must prove

- The cause first: a run that makes the crash happen again, or a reason
  why it cannot be made again. Say it in this item.
- If the crash is the analyzer's and not the code's: the runner reports it
  as a crash of the analyzer, by name, and not as an analyzer error of the
  code. A Pester test of the runner's answer with a stand-in that throws.
- The runner never reports the suite as passed when the analyzer did not
  run (hard rule 13): a test that a throw ends the run as failed.
- A mutation check for each new rule of the runner.
