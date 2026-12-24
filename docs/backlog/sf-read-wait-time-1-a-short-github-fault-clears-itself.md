# SF-READ-WAIT-TIME-1: a short GitHub fault clears itself and does not leave the job waiting for the owner

**DONE 2026-12-24.** PR: fix/sf-read-wait-time-1-a-short-fault-clears-itself. Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 7). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-READ-WAIT-TIME-1** | 2026-12-24. **A job waits for the owner only after 2 hours of failed reads, and the coordinator ends that wait when GitHub answers again** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 7) found
these lines in `main` at c2fc9f2:

- Failed reads count coordinator runs, not time
  (`Get-SfNextStep.ps1:635-651`). Several runs close together, for example
  a burst of events, reach the limit in a few minutes.
- A wait for the owner never clears itself (`Get-SfNextStep.ps1:591-602`),
  even when the read works again.
- The sweep skips such jobs (`CoordinatorJob.ps1:856`).

So a short GitHub fault becomes hand work for the owner.

## What to do

- Count failed reads by time since the first failure, not by runs.
- When a read works again, clear the wait that a failed read caused. Never
  clear a wait that the owner set, or a wait for another reason.

## What it must prove

- A unit test: five failed reads in two minutes do not put the job in a
  wait for the owner; failed reads over the time limit do.
- A unit test: a job that waits because of failed reads goes back to its
  step when the read works again.
- A unit test: a job that waits for the owner for another reason stays in
  the wait when a read works.
- Mutation checks: count runs again in place of time; clear every wait; a
  test fails for each.

## Done (2026-12-24)

**What changed** (design section 14.1).

- The limit is a time. A job waits for the owner only when its reads failed
  for 2 hours, in 3 runs in a row or more. The status comment holds the time
  of the first failed read (`failedReadSince`). A missing time, a bad time or
  a clock that went back is Not known, and the time starts again.
- The coordinator ends its own read wait when all reads work again, and the
  job goes on in the same run. The status comment holds a mark
  (`readWaitAt`), and the issue events must show that the coordinator set the
  label for that wait. A label of the owner, a second reason and an author
  that is Not known all keep the wait.
- A wait whose failed read is the scripts of the work type ends only when the
  scripts can be read, if the next step starts a worker. If the job starts no
  worker now (the pause is on, or there is no room for a builder), nothing
  reads the scripts, and the wait ends.
- The hourly run reads the comments of each job that waits for the owner, and
  steps only a job with the mark.
- Schema `job-status` is version 4. The module and the app read versions 1 to
  4.
- `Get-SfRunCount` holds the count with its time, for other counts too.

**The owner can reverse:** the 2 hours, the 3 runs, and the rule that the
coordinator ends its own read wait.

**Tests.** New: `tests/unit/ReadWait.Tests.ps1`. More cases in the step
table, coordinator, status comment, merge command and app tests. Two
kill-resume tests stop the end of a read wait before each write, one with a
lock and one with no lock. The first draft of the code was written before its
tests. The mutation checks show that each rule has a test that fails without
it.

**Mutation checks.** 47 applied, 47 caught. They include: count runs in place
of time, clear every wait (with no look at who set the label, and with no
look at the mark), and each rule of the proof.

**Full suite, before the review.** 6292 passed, 0 failed, 3 skipped, and the 10 node test files
passed, on the merge of main at 38bcce6.

**Found on the way.** The settings file can name a coordinator with no GitHub
App. The label of the owner then looks like the coordinator's, so such a
label is never proof.

**Left out.** SF-READ-WAIT-EVENT-PROBE-1: nobody has measured what GitHub
shows on a label event of a coordinator. If a fact differs, the wait stays.
SF-READ-WAIT-END-MERGED-1: a stop between the two writes of the end, at Merged
or Stopped, leaves the old wait in the status comment.
SF-OWNER-LABEL-RULE-1 has a note: its rule must let this one removal count.
Design section 14.1 says exactly which one, and names the two small gaps
that stay.

**Review round 1** (commit 91cea16, FIX FIRST). In this round each test came
first and failed for its reason before the fix.

1. The write of the decider's "not sure" answer (`Set-SfStatusDoneMeans`) kept
   the mark, so the label after it could look like the read wait's own. It now
   takes the mark away. The other writers were checked: the step table sets the
   mark only for a read wait past its limit, and the merge command writes none
   (a new test). The app writes no status comment.
2. With the comment lock, a job whose one failing read is the scripts of the
   work type got a claim and a release in every hourly run. While the status
   comment counts failed reads, the run now reads the scripts before the claim
   too. Three hourly runs make no write.
3. Design section 15 had old versions for the readers of the status comment,
   the registry and the settings file: corrected.
4. When the stop of a job itself throws, its label could stand beside a mark
   whose own label was never set. The run now takes the mark away first
   (`Clear-SfReadWaitMark`). It sets no label if that write fails or the mark
   is Not known. A kill-resume test stops the run before each of the two
   writes. The tests of SF-RUN-JOB-ISOLATION-1 did not change.
5. Notes: the gap of an owner's tool with the coordinator's login and GitHub
   App is in the design and in SF-READ-WAIT-EVENT-PROBE-1. The sentence about
   the scripts now says what happens when no worker starts.

The first full suite of the round had 3 failures: a test that came with main
(`JsonListRead.Tests.ps1`) built older status comments with fields of version
4. It now takes them out, and it reads version 4 too.

The full suite after that: 6728 passed, 0 failed, 3 skipped, and the 11 node
test files passed, on the merge of main at 959b762.

Mutations of the round: 13 applied, 13 caught. One survived the first pass
(the scripts read before the claim for every job) and showed a missing test,
which was added.

**Review round 2** (commit a8e2c15, FIX FIRST). One finding, correct.

1. The fix of finding 4 set no label for a job with two status comments of
   the coordinator whose stop throws, also with no mark in them. The job never
   reached the owner, and each hourly run with the comment lock posted a claim
   and a release. The run now looks at each status comment, takes a mark away
   where there is one, and then sets the label. It sets no label only when
   GitHub does not answer the read or an edit.
2. The gap of a second status comment that is deleted later was also there in
   a normal step: with two status comments, the step set the label beside the
   mark. The same function runs there now, and the gap is closed. The tests
   delete a comment and show that the wait stays.

Each test of this round failed first for its reason. Mutations: 12 applied,
12 caught.

**The merge of main with SF-DECIDER-FIRE-1** (after review round 2). Both
branches passed alone, and together they had two defects at To sort. Tests in
`Coordinator.Tests.ps1` and `DeciderAsk.Tests.ps1` showed them first.

1. The coordinator reads nothing for the decider while the job ticket has
   `factory:needs-owner`. So the run that ends a read wait saw "The decider
   gave no answer" as a second reason, and the job stayed with the owner. The
   run now does these reads when the label is the read wait's own. If one of
   them fails, the read wait stays.
2. A label that no owner removed is a wait that no owner ended, so the job
   would wait for the owner again and never ask the decider. The pair of
   events of the coordinator's own read wait does not count now. The status
   comment must show no other wait for the owner.

Two tests of SF-DECIDER-FIRE-1 made three failed reads in 3 minutes. Their
clock now moves 61 minutes for each run, because the limit is a time.

Mutations for the merge: 14 applied, 13 caught. One was not a break: with no
check of the login, an event with no GitHub App still matches no source. The
mutation that breaks that rule is one of the 13. Another survived first and
showed a gap: with a label event that is Not known, the read wait became the
owner's for good. It is a failed read now, so the read wait stays.

**Review round 3** (commit ffa43b1, a second reviewer). Two findings, both
correct.

1. At To sort, the rule for a set and a removal by the coordinator source took
   any such pair for a read wait. A stop that throws sets only the label. A
   worker with the same login and GitHub App could remove it, and the decider
   was asked. The status comment must now agree: it shows the read wait, or it
   was written at or after the removal and shows no wait for the owner. An
   older status comment is not enough: a test has that case. What still stays
   is gap 3 of design section 14.1, and the item SF-OWNER-LABEL-RULE-1 names
   it.
2. Two sentences of design section 15 said that the settings reader stops at
   version 9. They name no last version now. The other version ranges in the
   changed lines agree with the merged code: the registry reader reads 1 to 3,
   and the status comment reader reads 1 to 4.

The new tests failed first for their reason. Mutations of the round: 6
applied, 6 caught.

The merge of main brought tests of SF-LABEL-REPAIR-PARTIAL-1 that wrote a
version 3 status comment, with no conflict. They write version 4 now.

The pull request stays a draft for the owner, because of pull request 168.
