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