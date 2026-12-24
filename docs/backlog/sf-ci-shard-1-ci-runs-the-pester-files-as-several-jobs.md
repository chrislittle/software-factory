# SF-CI-SHARD-1: CI runs the Pester files as several jobs at once

**DONE 2026-12-24.** PR: feat/sf-ci-shard-1-pester-files-in-several-jobs. Filed 2026-12-14 by SF-TEST-PARALLEL-1. Kind: CI.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-SHARD-1** | 2026-12-24. **CI runs the Pester files as 3 jobs at once, and CI result fails when the jobs do not agree on the split** |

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

## Done (2026-12-24)

What changed:

- `tools/Invoke-SfPesterParallel.ps1` has `-Shard` and `-ShardCount`. Each job
  splits all the files into the shares, from the commit alone, and runs its
  own share as groups. It uses the split functions that the groups use.
- `-ShardReport` names a file. A share that passed adds one line to it: its
  number, the count of shares, the split id, its count of files and the count
  of all files. A share that failed adds no line.
- A share with no test file fails. Only share 1 can pass with none, and only
  when the caller ran the gates.
- `tools/Invoke-SfTests.ps1` passes the three options on. Share 1 runs
  PSScriptAnalyzer, and the node tests when `-NoJs` is not given. With no
  share option, the runner does all the checks, as before.
- Share 1 starts with a weight of 60 s for the gates, so it gets less of the
  tests. `Get-SfGatesWeight` says where the 60 s come from.
- `.github/workflows/ci.yml`: the job `tests` is a matrix of 3 jobs. Each job
  has one output for its share. The new step of `CI result`, "Every share made
  the same split", reads them. It fails on a different split id, a share that
  did not report, a different count of shares or files, a report that it
  cannot read, and files that do not add up to every test file.
- The first step of `CI result` did not change: the bootstrap writes the same
  script to a target, and a test holds the two together.
- `tests/test-timings.json` is measured again. 13 of the 70 files had no
  time, and the old times came from Windows.
- No action is new, and no permission changed. `docs/design.md` describes the
  CI of a target, not this repository's CI, so it did not change.

Why 3 shares:

- The run on main at 9ebfd27 (2026-12-18) spent about 13 s of fixed time in
  the job: 1 s for the checkout and 11 s for the modules. PSScriptAnalyzer
  took 37 s, and the tests took 549 s in 2 groups.
- The new times give, in seconds of the timings file, the longest share for
  each count: 503 for 1, 252 for 2, 168 for 3, 159 for 4 and for more.
- `Coordinator.Tests.ps1` alone takes 159 s, and one file runs in one process.
  So a fourth job saves about 9 s and costs a runner. GitHub runs at most 20
  jobs at once on its Free plan, and several pull requests share them
  (https://docs.github.com/en/actions/reference/limits, read 2026-12-24 in its
  source).

GitHub documents the join of the outputs of matrix jobs, each with its own
name: "When using a matrix, job outputs will be combined from all jobs inside
the matrix." It also says that an output with an empty value does not replace
a value of another matrix job
(https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax,
read 2026-12-24). The docs site was not reachable from the build machine, so
the pages were read in their source, the public repository github/docs at
commit 4810584.

Tests: 26 new cases in `tests/unit/PesterParallel.Tests.ps1` and 23 in
`tests/unit/CiResult.Tests.ps1`. They split this repository's own files into
1 to 8 shares, and run 3 shares in 3 processes. They lift the new step out of
`ci.yml` and run it on reports that the tool's own function writes. The
factory's own reader (`CiWorkflow.ps1`) still finds that `CI result` needs
every job.

Mutation checks: 37 applied, 37 caught.

- The split: the first weight not used; the gates weight given to a split by
  size; the gates weight not passed; each job runs share 1.
- The share: share 1 passes empty with no gates; another share passes empty;
  no report; a report from a failed share; the split id of one share only; the
  verdict on all the files; each of the 4 refusals of a wrong option removed.
- The runner: the analyzer in every share; the analyzer in no share; each of
  the 3 share options not passed on for one file.
- `ci.yml`: a share dropped from the matrix; an output dropped; an output that
  reads another share; `tests` dropped from `needs`; a fixed share in the
  command; `fail-fast: true`; the reports of another job.
- The split check: 11 mutations. Each rule was removed, and the sum of files
  was accepted when it is too high, too low, or zero.
- Two mutations survived at first. The runner had a second copy of the check
  of `-Shard` with `-ShardCount`: it is removed, and the tool alone refuses.
  The tests now also give each wrong option with one file.

Measured on the build machine (Linux, 4 cores, shared with another test run):

- The 3 shares of the merged branch, one after another: 24, 23 and 24 files,
  71 in all, the count of `*.Tests.ps1` files. The tests took 158 s, 251 s
  and 194 s. They passed 2050, 1905 and 2171 tests: 6126. The step "Every
  share made the same split" passed on their real reports.
- The full `./tools/Invoke-SfTests.ps1` with no share option, on the same
  files: all 71 files, 6126 passed, 0 failed, 3 skipped in 492 s.

**Not proven yet: one CI run on a pull request.** No pull request existed when
this was built. The session that coordinates the work writes the measured
values here, from the run on the head commit of the pull request:

| Value | Before: main at 9ebfd27, 2026-12-18 | With 3 shares |
|---|---|---|
| The tests, from the first start to the last end | 10m03s | not measured |
| Each share | one job | not measured |
| Files of the shares, added up | 70 | not measured |
| Count of `*.Tests.ps1` files on the commit | 70 | not measured |
| Run | 50357037675 | not measured |

New item:

- SF-COORDINATOR-TEST-SPLIT-1: the slowest test file sets the lower limit of
  the CI time.
