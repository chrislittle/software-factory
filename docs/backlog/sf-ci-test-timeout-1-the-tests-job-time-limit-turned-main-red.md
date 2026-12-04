# SF-CI-TEST-TIMEOUT-1: the time limit of the tests job turned main red after two merges

**DONE 2026-12-04.** PR: chore/ci-test-timeout. Filed 2026-12-04. Kind: CI.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-TEST-TIMEOUT-1** | 2026-12-04. **The tests job has a limit of 30 minutes, so a slow run no longer turns main red** |

## What it is

The job "Gates and Pester tests" in `.github/workflows/ci.yml` had a limit of
10 minutes. On 2026-12-04 the suite took 6 to 8.5 minutes on a pull request.
The runs on main after the merges of SF-WORKER-START-CLOUD-1 (PR 79) and its
sandbox record (PR 82) went past 10 minutes. GitHub cancelled the tests job,
and `CI result` failed on main both times.

Both pull requests had a passed `CI result` on their head commit before the
merge. The session that merged them watched only the pull request, not the
run on main after the merge, so nobody saw main go red for about an hour.

## What it must prove

- The tests job has a limit that the measured runs do not reach: 30 minutes,
  about three times the slowest measured run. A run that hangs still stops.
- A test fails when the limit is not 30 minutes, with a mutation check.
- The run on main after this merge passes.

## Done (2026-12-04)

- `ci.yml`: the tests job limit is 30 minutes, with a comment that says why.
- `tests/unit/CiResult.Tests.ps1`: a new test reads the limit of the tests
  job. It failed against the old limit of 10 for the right reason.
- Mutation: the limit set back to 10 fails the test.
- Found on the way: the merge helper the coordinating session uses now also
  waits for `CI result` of the run on main after each merge. A red main is
  reported at once. That helper is a session tool outside the repository.
- Not done: the suite gets slower with each item. A faster suite (for
  example, test files in parallel) is SF-CI-SUITE-TIME-1.
