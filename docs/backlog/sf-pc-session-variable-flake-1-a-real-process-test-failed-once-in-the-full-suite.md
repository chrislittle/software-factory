# SF-PC-SESSION-VARIABLE-FLAKE-1: a test that starts a real process failed once in the full suite and passed alone

**OPEN.** Filed 2026-12-16 by SF-ROUTE-RISK-LABEL-1. Kind: code.

> **Open board** | Open work | 41 | **SF-PC-SESSION-VARIABLE-FLAKE-1** | **A test of the PC worker start failed once in the full suite, and passed alone and in the next full run** |

## What is wrong

In one full run of `./tools/Invoke-SfTests.ps1` (6 groups at once,
2026-12-16, branch fix/sf-route-risk-label-1-branch-risk-label), the test
"the PC command keeps its own variables and values after the start" in
`tests/unit/PcSessionVariable.Tests.ps1` failed at its line 182 with
"Expected $true, but got $false". That line waits up to 60 seconds for the
worker's `exit.json`. The same file passed alone (41 of 41), and the next
full run passed (5389 passed, 0 failed). The branch did not change that
code. The cause is not known: a slow process start under load is one
possible cause, and nothing measured it.

Seen again on 2026-12-24 (SF-CI-CONTINUE-ON-ERROR-1, 2 groups at once, with
other test runs on the same machine): the test "the tool that the wrapper runs
has none of the session names, and keeps PATH and the other names" failed at
line 163 with "Expected 0, but got $null". The file passed alone two times (41
of 41). The test waits until `exit.json` exists, then reads it. One possible
cause is a read between the creation of the file and its text. Nothing measured
it.

## What it must prove

- The cause, measured: the time the process start takes in a full run, or
  the state of the folder when the wait ends.
- A fix that makes the test fail only for a real defect, with a test or a
  run log that shows it.
