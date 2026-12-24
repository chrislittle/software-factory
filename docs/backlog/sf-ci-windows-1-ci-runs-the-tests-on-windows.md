# SF-CI-WINDOWS-1: the factory's CI runs the tests on Windows too

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: CI. The owner decided on 2026-12-10 (SF-OWNER-DECISIONS-1): add the Windows job.

> **Open board** | Open work | 10 | **SF-CI-WINDOWS-1** | **The factory's CI tests on Linux only, and the owner and most builders use Windows: the owner decided to add a Windows job** |

## The owner's decision (2026-12-10, SF-OWNER-DECISIONS-1)

- The owner answered "agree" to one Windows job that `CI result` needs.
- The job costs no money. The repository is public (`gh repo view --json
  visibility` gave `PUBLIC` on 2026-12-10). GitHub's billing page says:
  "The use of standard GitHub-hosted runners is free: In public
  repositories."
  (https://docs.github.com/en/billing/concepts/product-billing/github-actions,
  read 2026-12-10). The prices below apply only to a private repository.

## What it is

The factory's CI runs on Linux only. A Windows runner costs $0.010 a minute,
and a Linux runner $0.006 (https://docs.github.com/en/billing/concepts/product-billing/github-actions,
read 2026-11-29 by the review). The change is one `windows-latest` job that
runs `./tools/Invoke-SfTests.ps1`, and that `CI result` needs. The owner
decides the spend (docs/owner-actions.md).

The action is pinned by its full commit SHA, and the `CI result` gate test
reads the new job.

## What it must prove

- `CI result` needs the Windows job: the CI result test fails when the job
  is not in its `needs`.
- One pull request shows the Windows job passed on its head commit.
- The minutes of one run are measured and written in this item.

Found again by SF-SECURITY-REVIEW-1 (SR-07), 2026-11-29: CI tests on Linux only, and `HttpListener` has another implementation on Windows. The review's own full run on Windows 11 passed in 736 seconds (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 3 (blocks the main goal): a Windows target has no builder off the PC. `src/routines/cloud-worker.prompt.md` steps 3 and 9 install Linux PowerShell and the factory's own test tools for every target; the runner pool is Ubuntu (design line 3772); routing knows only `pc-tools` and `local-suite` (`JobRouting.ps1:236-246`); the PC worker clone limit is 180 seconds and the path limit is 160 (`PcWorkerStart.ps1:50,141-146`); the factory's CI runs on Linux only.

## Part 1: the job is built, and no Windows run is measured (2026-12-24)

This item stays open until a pull request shows the job on Windows.

What changed:

- `.github/workflows/ci.yml` has the job `windows` on `windows-latest`, and
  `CI result` needs it. It is a matrix of 3 shares, as the job `tests` is
  (SF-CI-SHARD-1). No action is new: `actions/checkout` has the same commit
  SHA. The workflow token still has only `contents: read`.
- Each share runs `./tools/Invoke-SfTests.ps1` with no `-NoJs`. So share 1
  also runs PSScriptAnalyzer and the node tests on Windows. A separate job for
  the node tests would cost one more runner.
- The step "Every share made the same split" of `CI result` reads the reports
  of both systems. Each rule holds for each system, and a message names the
  system. The two systems must also count the same test files.
- Why 3 shares: one full run took 736 seconds on a PC with Windows 11 on
  2026-11-30, and the repository has more tests now. The time on a GitHub
  runner is not measured. If the measured time says so, the count can change.
- One run now has 8 jobs, and it had 5.

Tests that a system skips, each with its reason in the test file:

| Test file | Test | Skipped on | Why |
|---|---|---|---|
| `PcToolSignIn.Tests.ps1` | a program file gives its full path, as a program | Windows | The planted program is a shell script with no extension. Windows does not run such a file as a program. |
| `PcToolSignIn.Tests.ps1` | a `.cmd` file and a `.bat` file give their full path (2 tests) | Linux | Only Windows runs these files. |
| `PcWorkerScript.Tests.ps1` | a `claude.cmd` with no script beside it starts no worker | Linux | Only Windows finds a `claude.cmd` as the `claude` command. |

`AppServerStall.Tests.ps1` runs on both systems. It asks for another answer on
Linux, and says why.

What the read of the tests and the runner for faults on Windows found:

- No fault that the code or a document shows, so no test changed its rule.
- `.gitattributes` sets `eol=lf` for every text file, so a checkout has the
  same bytes on both systems. The split counts no carriage return.
- The split and the file lists use forward slashes on both systems.
- The tests that make a commit give their own name and email to git.
- Not known until a run shows it: tests with a time limit on a slow runner,
  and the path of the temporary folder of the runner.

Tests: 45 cases in `tests/unit/CiResult.Tests.ps1`, and 34 before. They hold
the Windows job to the rules of the Linux job, and run the split check with
wrong reports from each system in turn. They also hold the pinned module
versions of both jobs to `tools/Invoke-SfTests.ps1`, and every action to a
full commit SHA.

Mutation checks: 31 applied, 31 caught.

- The job: not in `needs`; on another system; a share or an output dropped;
  an output that reads another share; `fail-fast: true`; `-NoJs` or
  `-TestsOnly` added; no report; `continue-on-error`; another time limit;
  another module version in one job and in both; an action with a tag; a
  write permission.
- The split check: the Windows reports read from the Linux job; one system
  only (2); old reports used for reports that cannot be read; no report
  accepted; the problems of a system lost; the two counts of test files not
  compared; each of the 7 older rules removed; the sum of zero accepted; the
  step passes with a problem.

The full `./tools/Invoke-SfTests.ps1` on Linux with main merged in: 72 files,
6202 passed, 0 failed, 3 skipped in 647 s, and the node tests passed.

Not proven yet:

- One pull request shows the Windows job passed on its head commit.
- The minutes of one run: not measured.
