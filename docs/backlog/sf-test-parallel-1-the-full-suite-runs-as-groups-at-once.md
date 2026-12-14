# SF-TEST-PARALLEL-1: the full Pester suite runs as groups of files at once on the PC

**OPEN.** Filed 2026-12-14. Kind: tools.

> **Open board** | Open work | 15 | **SF-TEST-PARALLEL-1** | **The full Pester suite runs one file after another in one process: it takes about 14 minutes in CI and longer on the PC** |

## What it is

`tools/Invoke-SfTests.ps1` runs all 56 Pester files in one process, one file
after another. The CI job "Gates and Pester tests" takes about 14 minutes,
and the run on the owner's PC takes longer. Most of the time goes on the
start of each file (SF-TEST-SPEED-1), and one process uses one core.

The runner of another project already runs its files as groups in separate
processes, balanced on measured seconds kept in its repository. Its comments
hold the lessons it measured. This item ports that runner, with the names
and rules of this repository.

## What it must prove

- The split of the files into groups is deterministic: two processes make
  the same split, ties go to the name in ordinal order, and every file is in
  exactly one group.
- The groups are balanced on the measured seconds in `tests/test-timings.json`.
  A file with no time gets the median of the measured files. With no
  measured file, the size of each file is the weight.
- The run fails when a group fails, when a group ends with no result, when a
  group does not finish in its time limit, and when a file is missing from
  the merged result, runs twice, or was not asked for.
- Each group runs in its own pwsh process with no window, and with its own
  temporary folder.
- The Pester version pin, the install check and the gates stay as before.
- A test that shared a temporary folder with other test processes no longer
  does.
- The wall time of the full suite on the PC, before and after, measured on
  the same commit.
