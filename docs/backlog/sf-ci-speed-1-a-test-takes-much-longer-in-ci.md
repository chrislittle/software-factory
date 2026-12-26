# SF-CI-SPEED-1: a test share takes about 5 times as long in CI as on the build machine

**OPEN.** Filed 2026-12-25 by SF-CI-BALANCE-1. Kind: CI, measurement.

> **Open board** | Open work | 43 | **SF-CI-SPEED-1** | **The same test share took 1200 s in CI and 221 s on the build machine, and the cause is not known** |

## What it is

In run 499 (51788334370, main at 3c32b11d), the tests of share 1 took 1200 s
on Linux and 1120 s on Windows. The same share took 221 s in a Linux container
with 4 cores. Share 2 of that run took 490 s and 521 s.

Known differences: CI has PowerShell 7.6.11, and the container has 7.5.4. The
file system, the memory and the processor can differ too. None of these is measured.
That share imported the module many times, and SF-CI-BALANCE-1 made an import
faster. So a part of the difference can be gone.

Since SF-CI-BALANCE-1, each share in CI writes the seconds of its files and
blocks to its log.

## What SF-CI-FAST-1 found (2026-12-25)

Computed from the CI logs of 2026-12-25 and one container, by a fit over the
small test files: one import of the module took about 1.9 s in CI on Linux,
2.8 s on Windows, and 1.07 s in the container. An import is now two to three
times faster in the container. `Test-Json` no longer checks an accepted text
again. The times after these changes are not measured in CI.

The work:

- Compare the seconds of each file in the logs of one CI run with the same
  files on the build machine. Say if every file is slower by one factor, or if
  some are far slower.
- If some are, find what they do: an import, a child `pwsh`, `Test-Json`, files.
  `Test-Json` is about 24% of `Coordinator.Tests.ps1` on the build machine.
- Fix the cause, or record why it stays.

## What it must prove

- The seconds of each file from one CI run on Linux and one on Windows, beside
  those of the build machine.
- The cause of the largest difference, from a measurement, not from a guess.
- If something changes: the time of one CI run before and after.
