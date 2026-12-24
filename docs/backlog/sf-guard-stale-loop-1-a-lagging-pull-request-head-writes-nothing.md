# SF-GUARD-STALE-LOOP-1: a pull request head that lags the branch makes every run write nothing, with no count

**DONE 2026-12-24.** PR: fix/sf-guard-stale-loop-1-stale-head-is-counted. Filed 2026-11-29 by SF-COORDINATOR-GUARD-1 (review). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-GUARD-STALE-LOOP-1** | 2026-12-24. **A pull request head that stays behind the branch is counted, and after 2 hours and 3 runs the job waits for the owner** |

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
- A test that a single stale run after a push still writes nothing.
  (Changed 2026-12-24. The item said "a single stale run still writes
  nothing". A run that writes nothing leaves nothing on GitHub, so no later
  run could count it, and state never lives in a session (CLAUDE.md hard
  rule 3). So the first run with a branch that did not move writes the count.)
- A mutation for each rule.

## Done (2026-12-24)

What changed (design section 5, A stale head that stays):

- After a stale decision the coordinator reads the branch again. If the branch
  shows another commit, it was a push: the run writes nothing, as before. If
  the branch cannot be read, the run writes nothing and says Not known.
- If the branch did not move, the step table counts the run in the status
  comment: the new field `staleHead` (schema `job-status` version 5) holds the
  two commits, the runs and the time. The reason names the two commits.
- The limit is the limit of the failed reads: 2 hours and 3 runs
  (`Get-SfRunCount`). A burst of events in a few minutes does not reach it.
- Past the limit the job waits for the owner: the status comment first, then
  the label. The owner removes the label.
- Another pair of commits starts the count again. Every other status write of
  a run whose reads all work takes the count away. A failed read keeps it.
- No refusal of the guard changed, and no file of the guard.

The owner can reverse two choices: the limit of 2 hours and 3 runs, and the
write in the first run.

Tests: `StepTable.Tests.ps1`, `Coordinator.Tests.ps1` (kill and resume at each
write, with both lock choices), `JobStatusComment.Tests.ps1`,
`DoneMeans.Tests.ps1`, `MergeCommand.Tests.ps1` and the node tests of the app.
The new tests failed before the code.

Mutation checks: 47 applied, 47 caught (one breaks the app's list of versions). On the first pass 3 rules had no test
that failed (the version 6 answer of the reader, the required time in the
schema, the words of the read before the claim). Each has a test now, and each
mutation was run again.

Full suite with main merged in: 8242 passed, 0 failed, 3 skipped, and the 11
node test files passed. Main moved after that run. The touched test files and
the changed gates ran again after the last merge.

Not verified: nobody has seen GitHub keep a late pull request head. The change
was not run in the sandbox. No gap was left without an item.
