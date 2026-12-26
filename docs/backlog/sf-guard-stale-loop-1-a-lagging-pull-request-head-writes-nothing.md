# SF-GUARD-STALE-LOOP-1: a pull request head that lags the branch makes every run write nothing, with no count

**DONE 2026-12-26.** PR: fix/sf-guard-stale-loop-1-stale-head-is-counted. Filed 2026-11-29 by SF-COORDINATOR-GUARD-1 (review). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-GUARD-STALE-LOOP-1** | 2026-12-26. **A pull request head that stays behind the branch is counted, and after 2 hours and 3 runs the job waits for the owner** |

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

## Done (2026-12-26)

Built 2026-12-24, and joined with the new read wait on 2026-12-26 (the last
part of this section).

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

Mutation checks: 47 applied, 47 caught (one breaks
the app's list of versions). On the first pass 2 rules had no test that failed:
the required time in the schema, and the words of the read before the claim.
Each has a test now. A third mutation, the version 6 answer of the reader, was
not caught by `JobStatusComment.Tests.ps1`, but `DoneMeans.Tests.ps1` covered
that rule. Both files have a test now. Each of the three was run again.

Review round 1: the review found no defect in the change. Its 5 mutations were
all caught. It found one gap, which was on `main` before: a push between the
read of the branch and the read of the pull request list makes the job wait
for the owner at once. That is its own item now, SF-PULL-HEAD-LIST-1. The
design names it, and says that the end of a read wait starts the stale count
again. This round changed words and items only.

Full suite at that time: 8487 passed, 0 failed, 3 skipped, and the 14 node test files passed, at
7991fb34. The run before it had 1 failure, a time limit in
`PcWorkerScript.Tests.ps1` (42 seconds, and the limit is 40) on a busy
machine. That file passed alone, and this branch does not change it. Main
moved after the full run: the touched test files ran again.

### The join with the separate read wait mark (2026-12-26)

SF-READ-WAIT-TIME-1 was built again: a failed read no longer uses
`factory:needs-owner`. This branch took that change. Its own rules are on top:

- `staleHead` is the one new field of `job-status` version 5. Version 4 has
  `failedReadSince` and `readWaitAt`.
- **A good run leaves no old stale head.** Before, a run whose step writes no
  status left it: a head commit that moved, or a title with no item ID. A later
  stale head then continued the old count, and its reason gave a time from
  before the good run. The write that takes an old count of failed reads away
  (`Get-SfReadCountReset`) now takes the stale head too, also after a stop that
  writes no status: a failed step, the step limit and the lock notes. So a push still makes
  no count and no wait, but it has one status write when an old count is there.
- The stale head stays beside a wait for the owner that the status comment
  shows: no run asks the guard then.
- The second read of the branch is a read. If it fails, no old count goes.
- **The label factory:needs-owner that the owner set by hand.** Before, the
  first run with a stale head ended the search for the reason with the general
  sentence, and nothing counted. Now the run counts, and at the limit the owner
  reads the two commits (SF-OWNER-WAIT-REASON-1).
- Two sentences of the reason have the words that the words check on `main`
  accepts.

Tests: whole runs with the lock and with no lock, for a push after a count, a
stop before each write of that run, a second read that fails, a title with no
item ID, the label set by hand, the label removed by the owner and by another
account, and failed reads before and after a stale head. Tests of the step
table for a worker past its time limit, a merged job and an accepted risk. The
tests of the new rules failed before the code.

Mutation checks of the join: 63 applied, 63 caught. 59 ran before the last merge of
SF-READ-WAIT-TIME-1 (bda2da90), and 4 after it. One of the 63 needed a new test
first: with the lock, the read before the claim finds the old stale head of a
job whose step writes nothing. For the coordinator, the mutations ran against a
copy of `Coordinator.Tests.ps1` with only the groups of tests of the stale head,
the guard and the title.

Checks of the join: `Coordinator.Tests.ps1` 1443 passed, `StepTable.Tests.ps1` 808,
and 19 more test files and the 14 node test files with no failure. The full suite did not run on this branch, because
another builder tested on the same machine.

Not verified: nobody has seen GitHub keep a late pull request head. The change
was not run in the sandbox. The one gap that is left is
SF-PULL-HEAD-LIST-1.

### Review of the joined branch (2026-12-26)

The independent review of fb5feafb said SHIP. It gave three small points:

1. **The count after another account removed the label.** The label rules set
   the label again, but the status write set `staleHead` to null. After the
   owner's own removal the count then started at 1, and the design says that
   the next run makes the job wait again. Now that write keeps the count of the
   wait. A stop for the round or the work type still sets it to null.
2. **A branch that is not on GitHub.** Past the limit, the reason told the
   owner to wait until the branch and the pull request show the same commit.
   With no branch, that never occurs. Now the reason names the branch, and says
   to restore it at the head commit of the job, or to close the job ticket.
   The coordinator gives the step table `staleHeadNoBranch` for this.
3. **An old reason at Merged and Stopped.** It was there before this item. The join
   with SF-READ-WAIT-TIME-1 (below) solves it.

Tests: the step table for each value of `staleHeadNoBranch`, for a removed
label with the wait shown and not shown, and for a changed round. Whole runs
for a deleted branch, and for a removal by another account and then by the
owner, with the lock and with no lock.

Mutation checks of this part: 9 applied, 9 caught. The two for the coordinator ran
against the copy with only some groups of tests, as before.

Checks of this part: `Coordinator.Tests.ps1` 1443 passed, `StepTable.Tests.ps1` 815,
`ModuleWords.Tests.ps1` 207, `Boundary.Tests.ps1` 266, `NoLiveIdentifiers.Tests.ps1` 28,
`Ledger.Tests.ps1` 20 and `SourceHygiene.Tests.ps1` 13, with no failure. The full suite did not run.

### Second join with SF-READ-WAIT-TIME-1 (7ec5ceaa, 2026-12-26)

- The stale head follows the same resets as the count of failed reads. It goes
  when a push or a title with no item ID comes after the owner ended the wait,
  at a stop, and at Merged and Stopped with the label off. It stays beside a wait
  that the comment shows with the label on.
- **A defect of the join.** When the schema refused the status document of a
  stale head, the step table wrote the label two times, and before the status.
  Now the order is the one of the step, with one label write. Under the limit,
  the wait has another reason, so the count goes.
- No whole run reaches that case today: the question to the guard has a status
  document too, and the schema refuses that one first. The tests of that rule
  are in the step table only.
- The old reason at Merged and Stopped was measured with the fake GitHub, and it
  is gone. SF-MERGED-HAND-LABEL-1 says what is still open.

Tests: whole runs with the lock and with no lock, for a push and for a title
with no item ID after the owner ended the wait; for Merged and Stopped with the
label removed, with no label, and with a part that nobody can read; and for a
work type label that no status document can hold.

The end of SF-READ-WAIT-TIME-1 (fef09f29) is in the branch too. A title with no
item ID drops the sentences of what "done" means again, and the list of actions
is a new list. SF-OWNER-WAIT-ENDED-BY-1 has the part that is left: at Merged, at
Stopped and for the title, no code checks who took the label off. That item now
names the count of a stale head too.

Mutation checks of this join: 16 applied, 16 caught. Four of them are earlier ones
on lines that the join changed. One was not caught at first: a late comment about
the title, beside a wait that the owner ended. It has a test now. The ones for
the coordinator ran against the copy with only some groups of tests, before the
merge of fef09f29. The five for the refused document and the label ran again after it.

Checks after fef09f29: `Coordinator.Tests.ps1` 1507 passed, `StepTable.Tests.ps1` 855,
`DoneMeans.Tests.ps1` 194, `CoordinatorNoMerge.Tests.ps1` 126, `ReadWait.Tests.ps1` 40,
21 more test files and the 14 node test files, with no failure. The full suite
did not run on this branch.

The review of the last join (ab3fd9de) found no defect in the code, and one
wrong sentence in design section 14.1: a push also ends the wait of a stale
head whose label write failed, and not only the owner. The sentence, the help
of `Get-SfReadCountReset` and SF-OWNER-WAIT-ENDED-BY-1 say it now. The words of
an old stale head on a merged job with the label on are in
SF-MERGED-HAND-LABEL-1. The full suite ran on the last commit; the pull request
has its result.
