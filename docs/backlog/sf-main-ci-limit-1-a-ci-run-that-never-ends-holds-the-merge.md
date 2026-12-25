# SF-MAIN-CI-LIMIT-1: a CI run on main that never ends holds every merge with no limit

**OPEN.** Filed 2026-12-25 by SF-RUNNING-WORKER-NO-END-1 (it was there before that branch). Kind: design and code.

> **Open board** | Open work | 154 | **SF-MAIN-CI-LIMIT-1** | **A CI run on main that never ends keeps each job at CI in a plain wait with no time limit** |

## What is wrong

Design section 5, Which refusals clear by themselves. The guard refuses a
merge while a CI run on the head of `main` "did not finish". The class of that
refusal is "clears by itself" (`Get-SfGuardRefusalRows`): the run ends, and
the next run asks the guard again.

Nothing in the factory checks that the run ends. If it stays queued or never
ends, each job at CI stays in a plain wait. No job gets `factory:needs-owner`,
and Your actions shows nothing.

The row for the CI result of the pull request ("did not finish") has the same
class and the same gap. It applies when a new run starts on a head commit
whose `CI result` passed before.

Not verified: how long GitHub keeps such a run before it ends it.

SF-CI-NO-RESULT-LIMIT-1 is the same gap before the guard is asked. One limit
can close both. SF-MAIN-NO-RUN-WAIT-1 is another case: no run on `main` yet.

## What to build

Decide in the design first: the time that the wait starts at, from GitHub's
own data, the limit, and who compares them. The refusal itself does not
change: only the wait after it gets an end.

## What it must prove

- A test with a run on `main` inside the limit: the job is a plain wait.
- A test with a run on `main` one minute past the limit: the job waits for
  the owner, with a reason that names the run. Nothing merges.
- The same two tests for the CI run of the pull request.
- A run with no time that can be read is Not known, and the job waits for the
  owner.
- A mutation of the compare makes a test fail.
