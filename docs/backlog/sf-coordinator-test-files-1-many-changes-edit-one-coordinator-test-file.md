# SF-COORDINATOR-TEST-FILES-1: the coordinator tests are several files, so that two changes do not meet in one file

**OPEN.** Filed 2026-12-26 by SF-COORDINATOR-TEST-SPLIT-1. Kind: tests.

> **Open board** | Open work | 46 | **SF-COORDINATOR-TEST-FILES-1** | **Most changes of the coordinator edit one test file of 12,000 lines, so two open pull requests can conflict there** |

## What it is

`tests/unit/Coordinator.Tests.ps1` has about 12,400 lines and 38 Describe
blocks. Most changes of the coordinator add tests to it. Two open pull requests
that do so can conflict, and then one of them waits.

SF-COORDINATOR-TEST-SPLIT-1 left the file whole. The runner cuts it into parts
by its Describe blocks, so more files make no CI job faster.

Do this item when builders wait for each other because of this file. Do it when
no other pull request that edits the file is open.

The work:

- Move the model of GitHub and the helpers of the root `BeforeAll` into one file
  that each test file loads, as `tests/unit/_ToSortGitHub.ps1` does.
- Move groups of Describe blocks into files by subject, with no change of a test.
- Move the block times in `tests/test-timings.json` with them.

## What it must prove

- The same tests by Context path, name, data and result, before and after.
- Each `It` block has the same text.
- A mutation of each group of rules fails the same tests before and after.
- The plan of the shares has no group that is longer than before.
