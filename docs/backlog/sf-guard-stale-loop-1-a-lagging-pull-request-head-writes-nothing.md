# SF-GUARD-STALE-LOOP-1: a pull request head that lags the branch makes every run write nothing, with no count

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-GUARD-1 (review). Kind: code.

> **Open board** | Stage 1: pieces | 37 | **SF-GUARD-STALE-LOOP-1** | **If GitHub gives the merge proof another head than the job read, every run writes nothing for the job and nothing counts the runs** |

## What it is

Design section 5, How the coordinator asks the guard. The job read takes the
head commit from the branch `factory/job-<n>` and from the list of the
branch's pull requests. The merge proof writer reads the pull request again
(`GET pulls/<n>`) and takes its head. When the guard's head commit is not the
head of the job read, the decision is stale: the run writes nothing for the
job, and the next run asks again.

That is right for a push between the two reads: the next run reads the new
head. But if `GET pulls/<n>` keeps giving another head than the branch (for
example a head that GitHub updates late, which is not measured), every run
is stale. The job then writes nothing in each run, no count of runs goes up,
and the owner is never asked. The job is stuck with no state the app shows.

## What it must prove

- A Pester test: a job whose proof head is stale in 3 runs in a row waits
  for the owner with a reason that names the two commits, by the rule of the
  count of failed reads (design section 14.1) or a count of its own.
- A test that a single stale run still writes nothing.
- A mutation for each rule.
