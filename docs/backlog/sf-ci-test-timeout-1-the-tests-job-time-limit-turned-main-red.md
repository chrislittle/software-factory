# SF-CI-TEST-TIMEOUT-1: the time limit of the tests job turned main red after two merges

**DONE 2026-12-04.** PR: chore/ci-test-timeout. Filed 2026-12-04. Kind: CI and process.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-TEST-TIMEOUT-1** | 2026-12-04. **The tests job has a limit of 30 minutes, and each merge is followed by a watch of main** |

## What it is

The job "Gates and Pester tests" in `.github/workflows/ci.yml` had a limit of
10 minutes. On 2026-12-04 the job took 5m42s (PR 78) to 8m38s (PR 76) on a
pull request, and 8m22s on main after PR 81. The runs on main after the merges
of SF-WORKER-START-CLOUD-1 (PR 79, run 47374418313) and its sandbox record
(PR 82, run 47384000289) were cancelled at 10m03s: "The job has exceeded the
maximum execution time of 10m0s". `CI result` failed on main both times.

Both pull requests had a passed `CI result` on their head commit before the
merge. The session that merged them watched only the pull request, not the
run on main after the merge. AGENTS.md section 3 asked only for that watch.
After PR 79, main was red from 16:28 to 16:35 UTC, when the run after PR 80
passed. After PR 82, main was red from 17:20 UTC until this merge.

## What it must prove

- The tests job has a limit that the measured runs do not reach: 30 minutes,
  about 3.5 times the slowest measured run. A run that hangs still stops.
- A test fails when the limit is not 30 minutes, with mutation checks.
- AGENTS.md says that each merge is followed by a watch of the run on main.
- The run on main after this merge passes. This is checked after the merge,
  by the session that merges, under the new AGENTS.md rule.

## Done (2026-12-04)

- `ci.yml`: the tests job limit is 30 minutes, with a comment that says why.
- `tests/unit/CiResult.Tests.ps1`: a new test reads the limit of the tests
  job only. It failed against the old limit of 10 for the right reason.
- AGENTS.md section 3: after each merge, watch the run on main for the merge
  commit; when `CI result` fails on main, fix main first.
- Mutations: 4 applied, 4 caught.
  - The builder: the limit set back to 10. Caught.
  - The independent review: the limit set to 10; the tests job's limit
    removed and the js job's limit set to 30; a second limit line added.
    Each caught.
- Review round 1 (FIX FIRST): the process fix was only in the session's own
  merge helper, so the rule went into AGENTS.md. The Done section had no
  mutation count. The times were rounded wrongly, and the red time on main
  was wrong. A new item for a faster suite repeated SF-TEST-SPEED-1, so it
  was removed. Each is fixed in this pull request.
- Not done: the suite gets slower with each item. A faster suite is
  SF-TEST-SPEED-1, which is open.
