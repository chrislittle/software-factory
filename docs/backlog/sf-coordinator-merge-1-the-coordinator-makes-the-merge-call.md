# SF-COORDINATOR-MERGE-1: the coordinator makes the merge call when the settings say coordinator-routine

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-GUARD-1. Kind: code and probe.

> **Open board** | Stage 1: pieces | 35 | **SF-COORDINATOR-MERGE-1** | **With mergeCall coordinator-routine, the coordinator refuses the merge call and the job waits for the owner** |

## What it is

Design section 5, How the coordinator asks the guard and Who makes the merge
call. SF-COORDINATOR-GUARD-1 joined the merge proof to the guard step. With
`mergeCall` `coordinator-routine`, the coordinator does not make the merge
call: the step table answers "refused", the job waits for the owner, and the
reason tells the owner to set `mergeCall` to `owner-command`. The step
table's `merge` action still throws in the coordinator.

Two reasons hold it:

- A cloud scheduled task's auto mode safety check refused the merge call
  before it reached GitHub (measured, SF-ROUTINE-PROBES-1, probe 3).
- The coordinator's trusted identity is shared with other cloud scheduled
  tasks until SF-COORDINATOR-SOURCE-1 and SF-VERDICT-SOURCE-1 close. A task
  that can write as the coordinator could then make the call.

What to build, after both items close and a probe shows a cloud scheduled
task can make the call:

- `Get-SfCoordinatorMergeCall` gives `allowed` for `coordinator-routine`.
- The `merge` action makes the merge call through the boundary with the
  commit the guard allowed in the same run, and only then moves the labels
  to Merged (design section 5, How a step stays safe to run again).
- The merge call needs a PUT on the merge path only. Today the one PUT is
  `Invoke-SfGitHubMergeCall`, which the merge command calls. A test proves no
  other PUT is possible.
- A merge call with no answer is Not known: the next run reads the pull
  request before it acts.

## What it must prove

- A Pester test: the merge call carries the commit of the guard's allow, and
  an allow for another commit merges nothing.
- A kill-resume test: a stop after the merge call and before the Merged
  label ends with the job at Merged and one merge call.
- In `factory-sandbox`: one job merges at the guarded commit, and a push
  after the guard makes GitHub refuse it.
- A mutation for each rule.
