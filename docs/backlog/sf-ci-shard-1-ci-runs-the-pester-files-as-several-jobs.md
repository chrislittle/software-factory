# SF-CI-SHARD-1: CI runs the Pester files as several jobs at once

**OPEN.** Filed 2026-12-14 by SF-TEST-PARALLEL-1. Kind: CI.

> **Open board** | Open work | 20 | **SF-CI-SHARD-1** | **CI runs all Pester files in one job: a matrix of jobs, each with a share of the files, can make CI faster** |

## What it is

The CI job "Gates and Pester tests" runs every Pester file on one runner.
SF-TEST-PARALLEL-1 runs the files as groups at once on one machine, and the
groups are balanced on the measured seconds in `tests/test-timings.json`. It
did not change `.github/workflows/ci.yml`.

A matrix of jobs can give each job one share of the files. Every job must
make the same split from the commit alone. If two jobs split differently, a
file can run twice or not at all, and every job is still green. The split
functions of `tools/Invoke-SfPesterParallel.ps1` already use only the commit's
data, in an exact order.

The work:

- `tools/Invoke-SfPesterParallel.ps1` gets `-Shard` and `-ShardCount`: run
  only one share of the split.
- `.github/workflows/ci.yml` gets a matrix for the Pester job. `CI result`
  still needs every job, and every job is pinned by its full commit SHA.
- Each share writes its split id. `CI result` checks that every share made
  the same split.
- The gates (analyzer, hygiene) run in one share only, and that share gets
  less of the tests.

This changes `.github/`, so the security pass reads it (AGENTS.md section 5).

## What it must prove

- Pester tests: every file is in exactly one share for each share count from
  1 to 8; two processes make the same split; a share with no file fails
  unless it is the gates share.
- `tests/unit/CiResult.Tests.ps1` passes with the matrix, and a mutation that
  drops one share from `needs` fails it.
- `CI result` fails when two shares report different split ids.
- One CI run on a pull request: the sum of the files of every share equals
  the count of `*.Tests.ps1` files, and the run is faster than the run
  before it, measured.
