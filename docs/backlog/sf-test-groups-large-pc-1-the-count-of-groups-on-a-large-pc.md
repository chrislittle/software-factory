# SF-TEST-GROUPS-LARGE-PC-1: the count of groups on a PC with more than 4 processors is not measured

**OPEN.** Filed 2026-12-25 by SF-CI-FAST-1. Kind: tests, measurement.

> **Open board** | Open work | 44 | **SF-TEST-GROUPS-LARGE-PC-1** | **A full test run on a PC with 16 processors uses 6 groups, and no measurement says if more is faster** |

## What it is

`Get-SfDefaultTestGroups` (`tools/Invoke-SfPesterParallel.ps1`) gives one group
for each processor up to 4. That is measured on a Linux container with 4
processors. A larger machine gets half of its processors, at least 4 and at
most 6. That is the old rule, and nothing measured it.

A PC also has other work: the owner's programs and other sessions. So the
fastest count is not always the right one.

## What it must prove

- The full suite on a Windows PC with 8 or more processors, on one commit, with
  nothing beside it: 4, 6 and 8 groups, then 4 again. Wall time, the count of
  tests passed and failed, and the least free memory.
- If the rule changes: the test of the rule has the new counts.
