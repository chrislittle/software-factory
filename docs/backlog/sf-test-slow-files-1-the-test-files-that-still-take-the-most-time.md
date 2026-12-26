# SF-TEST-SLOW-FILES-1: the test files that still take the most time, with the cause of each

**OPEN.** Filed 2026-12-25 by SF-CI-FAST-1. Kind: tests.

> **Open board** | Open work | 45 | **SF-TEST-SLOW-FILES-1** | **Some tests still wait on a real clock or do one thing again and again. Each cause is known, and none is fixed** |

## What it is

SF-CI-FAST-1 looked at each heavy test file with a profile. It left these, each
for the reason here. The seconds are of one file alone in a Linux container.

| File | Seconds | Cause | Why it stays for now |
|---|---|---|---|
| `Coordinator.Tests.ps1` | 411 | Pester's mocks are about 28% of it of a profile, and the rest is spread over the coordinator run | Another open branch edits the file. SF-COORDINATOR-TEST-SPLIT-1 has the split |
| `PesterParallel*.Tests.ps1`, `RunnerAnalyzer.Tests.ps1`, `RunnerOneFile.Tests.ps1` | 272 | About 90 runs of the runner in processes of their own, 3 to 4 s each. Most of that is the start of Pester | The process is what they prove |
| `PcWorkerFolder.Tests.ps1` | 70 | One test runs all of `PcWorkerStart.Tests.ps1` again, with a long temporary folder path. It takes most of the time | It proves each path of that file. A smaller proof needs a list of the tests that make a path |
| `JobLabelRules.Tests.ps1` | 68 | It tries every short sequence of label events. 58% is in `Get-SfTrustedLabelProblem` | The rule is a safety rule, and the full list is its proof |
| `MergeProof.Tests.ps1`, `CiResultJob.Tests.ps1`, `MergeCommand.Tests.ps1` | 90 | The reader of the CI workflow reads the same text again in each test | It is code that the guard uses |
| `PcToolSignIn.Tests.ps1` | 35 | One test waits the real 30 s limit of the sign-in read | It is a real clock. The limit has no parameter |
| `AppServerStall.Tests.ps1` | 35 | Eight tests each wait 4 s for a body that does not come | It is a real clock |

## What it must prove

- For each file that changes: the same tests by name, and the seconds before
  and after on one machine.
- For a file that stays as it is: the reason, in one line.
