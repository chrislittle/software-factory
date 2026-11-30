# SF-MAIN-NO-RUN-WAIT-1: right after a merge, the guard can see no CI run on main, and the job waits for the owner

**OPEN.** Filed 2026-11-30 by SF-SECURITY-PASS-STALL-1. Kind: probe, then code.

> **Open board** | Stage 1: pieces | 19 | **SF-MAIN-NO-RUN-WAIT-1** | **A job asked right after a merge can wait for the owner because CI has not started on main yet** |

## What is wrong

SF-SECURITY-PASS-STALL-1 classifies each refusal of the guard (design section
5, Which refusals clear by themselves). A mainGreen refusal other than "did
not finish" needs the owner. That includes "CI result on main: no run of the
CI workflow by GitHub Actions is on commit <x>."

A merge moves the head of `main`. A push to `main` starts CI there, but GitHub
creates the run after the push. If the coordinator asks the guard for another
job in that time, the guard finds no run on the new head of `main`. The job
then waits for the owner, and the owner must remove the label by hand, though
the run would have come.

How long that time is has not been measured. It is not verified that it is
long enough for a coordinator run to fall into it.

## What it must prove

- A sandbox measurement (factory-sandbox): the time from a merge to `main`
  until the CI run of the new head of `main` is listed by the REST interface,
  over at least 10 merges, with the date.
- If the time is not zero: a design change first, then a rule that the step
  table reads "no run on the head of main" as a plain wait for a fixed time
  after the head of `main` moved, and as an owner wait after it. Tests for
  both sides of the limit, and a mutation of each.
