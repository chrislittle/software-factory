# SF-CI-WINDOWS-1: the factory's CI runs the tests on Windows too

**DONE 2026-12-24.** PR: feat/sf-ci-windows-1-windows-test-job. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: CI. The owner decided on 2026-12-10 (SF-OWNER-DECISIONS-1): add the Windows job.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-WINDOWS-1** | 2026-12-24. **CI runs the gates, the Pester tests and the node tests on Windows too, and CI result needs them** |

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

## Done (2026-12-24)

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
- One run now has 8 jobs, and it had 5.

Tests that a system skips, each with its reason in the test file:

| Test file | Test | Skipped on | Why |
|---|---|---|---|
| `PcToolSignIn.Tests.ps1` | a program file gives its full path, as a program | Windows | The planted program is a shell script with no extension. Windows does not run such a file as a program. |
| `PcToolSignIn.Tests.ps1` | a `.cmd` file and a `.bat` file give their full path (2 tests) | Linux | Only Windows runs these files. |
| `PcWorkerScript.Tests.ps1` | a `claude.cmd` with no script beside it starts no worker | Linux | Only Windows finds a `claude.cmd` as the `claude` command. |
| `WorkerJobText.Tests.ps1` | the command of the brief runs in bash | Windows | On Windows, `bash` can be the one of WSL, with other paths. |

The last row came with a merge of `main` after the first run below.
`AppServerStall.Tests.ps1` runs on both systems. It asks for another answer on
Linux, and says why.

What the read of the tests and the runner for faults on Windows found:

- No fault that the code or a document shows, so no test changed its rule.
- `.gitattributes` sets `eol=lf` for every text file, so a checkout has the
  same bytes on both systems. The split counts no carriage return.
- The split and the file lists use forward slashes on both systems.
- The tests that make a commit give their own name and email to git.
- Two risks that only a run can show: tests with a time limit on a slow
  runner, and the path of the runner's temporary folder. No test failed for
  either one in the run below.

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

The first run on Windows, measured (pull request 174, run 51641798962 on the
head f24b3ed, 2026-12-24). The runner image was `windows-2025-vs2026`,
Microsoft Windows Server 2025. `CI result` passed.

| Share | Windows: job time | Windows: files | Windows: tests | Linux: job time |
|---|---|---|---|---|
| 1 of 3 | 7m10s | 27 | 2146 passed in 363 s | 5m19s |
| 2 of 3 | 6m26s | 23 | 2478 passed in 354 s | 7m04s |
| 3 of 3 | 3m53s | 24 | 1665 passed, 1 skipped in 202 s | 3m25s |
| All | 17m29s added up; 7m11s from the first start to the last end | 74 | 6289 passed, 1 skipped, 0 failed | 7m06s from the first start to the last end |

- Share 1 on Windows also ran PSScriptAnalyzer (81 warnings, no error) and
  the 10 node test files. All passed.
- Linux gave 6287 passed, 3 skipped and 0 failed. So each system has 6290
  tests. The skipped ones are in the first three rows of the table above.
- Both systems made the split 2f520536fec7 of the same 74 files.
  The head has 73 test files. The run had one more, from `main`: it is a pull
  request run, and GitHub merged `main` into the commit that it tested.
- The whole run took 7m29s, from its start to the end of `CI result`.
- The run is also the first one on Windows of the tests of
  SF-TEST-PATH-LENGTH-1. They passed at the usual length of the runner's
  temporary folder path, and in the test with the longer path.

The second run, 51643433736 on the head 9c2789c, also passed. The Windows
shares took 8m49s, 6m05s and 4m13s. The Linux shares took 5m58s, 6m27s and
3m20s. Each system has 6348 tests: Windows passed 6346 and skipped 2, and
Linux passed 6345 and skipped 3. So the slowest Windows share took from 7m10s
to 8m49s. Two runs do not show that no test fails now and then on Windows.

Why the count of 3 shares stays: the slowest Windows share took 6 seconds more
than the slowest Linux share in the first run, and 2m22s more in the second.
Two shares would take about 9 minutes each, from the 17m29s added up. More
shares can make a run like the second one shorter, by about 2 minutes at the
most while the Linux job stays the same. That is not measured, and each share
is one more runner.

Review (FIX FIRST, 1 must-fix, 3 notes; all are fixed in this pull request):

1. The table of skipped tests did not have the test in `WorkerJobText.Tests.ps1`.
2. The reason for 3 shares used one run, and the second run did not agree.
3. SF-WORKER-UNTRUSTED-TEXT-SANDBOX-1 said that its tests ran on Linux only.
4. A comment in `ci.yml` said that the check compares the lists of test files.
   It compares the counts.

No new item. The tests found no fault of the product or of a test on Windows.
