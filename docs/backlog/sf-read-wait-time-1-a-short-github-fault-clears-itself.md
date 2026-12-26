# SF-READ-WAIT-TIME-1: a short GitHub fault clears itself and does not leave the job waiting for the owner

**DONE 2026-12-25.** PR: fix/sf-read-wait-time-1-a-short-fault-clears-itself. Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 7). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-READ-WAIT-TIME-1** | 2026-12-25. **When GitHub does not answer, the job waits and then goes on by itself; the owner does nothing** |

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

- A unit test: five failed reads in two minutes do not give the job a read
  wait mark; failed reads over the time limit do. (Changed 2026-12-25: the
  first text said "a wait for the owner". The decision below replaced it.)
- A unit test: a job that waits because of failed reads goes back to its
  step when the read works again.
- A unit test: a job that waits for the owner for another reason stays in
  the wait when a read works.
- Mutation checks: count runs again in place of time; clear every wait; a
  test fails for each.

## Done (2026-12-25)

**What changed** (design section 14.1).

- The limit is a time: 2 hours since the first failed read, and 3 runs in a
  row. A missing time, a bad time or a clock that went back is Not known, and
  the time starts again.
- Past the limit, the status comment gets the read wait mark (`readWaitAt`).
  There is no label for it. One status write sets it, and one status write
  takes it away when all reads work. The job goes on in the same run, with no
  act of the owner.
- The coordinator never sets and never removes `factory:needs-owner` because a
  read failed. A wait for any other reason uses that label as before, also
  beside the mark. Only an owner ends it (SF-OWNER-LABEL-RULE-1).
- While the mark is there, no worker starts and nothing merges. The merge
  command, the merge job and the starts of cloud, Copilot and PC workers read
  the mark themselves. A mark that they cannot read is Not known.
- The guard, its proof and the label rules did not change.
- The hourly run steps a job with the mark, because no label hides it.
- The app shows the job in Problems and in the job panel, not in Your
  actions: the owner has nothing to do, with one exception (Limit, below).
- The read of who changed the labels can fail also when GitHub answers. Its
  reason gives the owner the steps that settle the labels.
- Schema `job-status` is version 4. The module and the app read versions 1 to
  4.

**Limit.** The read of who changed the labels can fail while GitHub answers.
Then the job does not go on by itself, and the owner has a task. The job is
still in Problems only, not in Your actions. The reason and the user guide give
the steps (decided 2026-12-25). The same is true for each cause that does not
end by itself, for example a script path that is a folder
(SF-WORKTYPE-SCRIPTS-NOT-FILE-1): the job shows in Problems and in the job
panel only, and the reason says that it goes on by itself.

**The owner can reverse:** the 2 hours, the 3 runs, the separate mark, and
that the app shows it only in Problems and in the job panel.

**Why the shape changed.** The first build used `factory:needs-owner` for the
read wait, and the coordinator removed the label when the reads worked. That
build had three reviews. Then SF-OWNER-LABEL-RULE-1 came to main: a removal by
the coordinator does not count, so the coordinator would set the label again.
The mark of its own needs no exception in that rule, no read of label events
and no second write.

**Tests.** `tests/unit/ReadWait.Tests.ps1` is new. The step table,
coordinator, status comment, merge command, cloud start, PC start and app
tests have more cases. The coordinator tests run whole runs on a model of
GitHub, with a comment lock and with none: a stop before each write of the
count and of the end of the wait; a label of the owner before, during and
after a read wait; and a worker that removes that label. Tests that held the
rule of the first build now hold the new one, each with a comment.

**Mutation checks.** 56 applied, 56 caught. They include: a limit with no time,
a limit with no count of runs, a mark that nobody can read taken as no wait,
a merge call or a dispatch with the mark there, and an end that takes the
owner's label off.

**New items.**

- SF-READ-WAIT-STEP-READS-1: a read that fails inside a step or the guard
  still makes the job wait for the owner.
- SF-READ-WAIT-END-MERGED-1: a merged or stopped job can keep an old read wait
  in its status comment.
- SF-CLOUD-START-RETRY-1: a cloud worker start that a read wait refused gets
  no second try.
- SF-READ-WAIT-OLD-REASON-1: a failed read writes over the reason of a wait
  for the owner whose label another account removed. After the merge with
  SF-OWNER-WAIT-REASON-1 it is smaller: only a reason that no later run can
  work out is lost.

**Review of the separate mark** (commit de936d4d, FIX FIRST). Each code fix
had a test that failed first.

1. A merged or stopped job got "The job goes on." for good. The end of a read
   wait now writes the sentence of the state, or the reason of the wait when
   no step comes. A failed read at these two states says no more that the job
   waits or goes on. The merge command and the worker starts say "the
   coordinator ends this wait", which is true at every state.
2. SF-WORKTYPE-SCRIPTS-NOT-FILE-1 still had the old rule. It has the new one.
3. A first time with the right shape and no real date made the merge command
   and the PC command throw. The answer is Not known, and nothing merges or
   starts.
4. A clock that went back took the mark away while a read still failed. The
   mark now stays until all reads work.
5. The design and the first proof of this item said that the wait reaches the
   owner as before. They now say where the app shows it.
6. The lost reason of an owner wait was there before: SF-READ-WAIT-OLD-REASON-1.

Mutation checks of the round: 13 applied, 13 caught. They include: "goes on" at
Merged and Stopped, a mark that a clock ends, and a bad time that throws in
the merge command and in the PC command.

**Merge with SF-WORKER-TIME-LIMIT-1 and SF-OWNER-WAIT-REASON-1**
(2026-12-25).

- The time limit of a worker: a failed read comes first. No worker reads as
  past its limit in such a run, and the read never sets the owner label. After
  good reads the time limit counts. A job with the mark starts nothing. The
  command on the PC still stops a worker past its limit.
- The search for the reason of an owner wait: SF-OWNER-WAIT-REASON-1 wrote
  `needsOwner` true in run 3 of the failed reads, and that ended the search.
  Now a failed read beside the label writes its count and its mark, with
  `needsOwner` false. The label stays.
- **Found: a lost reason.** With the mark in the status comment and good reads,
  the search got the answer "the read wait ends" and not the reason, and wrote
  the general sentence for good. The search now looks at the job with no mark.
- The words beside the label no longer say that the job goes on by itself.
  They say that the job also waits for the owner.
- The app shows a job with the label and the mark in Your actions and in
  Problems, while the status comment does not show the wait.

Tests: whole runs with the lock and with no lock. A stop comes before the
status write, then failed reads past the limit, then good reads: the true
reason, and the label still on. The same with a removal of the label by a
worker. Also a late worker beside failed reads of the branch and of the
comments. Each test that held an old rule changed, with a comment.

Mutation checks of the merge: 15 applied, 15 caught. They include: a failed
read that ends the search, a mark that stays in the search, a time limit that
comes before the failed read, and a start on the PC beside the mark.

**Review of the merge** (commit 46f07441, FIX FIRST). Nothing started, nothing
merged and no label went off, but some words were wrong. Each code fix had a
test that failed first.

1. The reason said that the job goes on by itself when it does not. After a
   removal of the label by another account, the reason now says that the job
   also waits for the owner. When the labels or who changed them were not read,
   or when they do not fit, the reason does not say what the job does next.
2. With labels that do not fit, no run wrote the status comment. So the mark
   or "The job goes on." stayed there. The step table now writes the label
   problem with the wait, and keeps the state and the round of the comment. It
   does this before the end of the read wait. The same is true for a stop.
   With the owner's label on at Merged, or at Stopped with labels that do not
   fit, the first good run takes the mark away too. A job ticket with no
   status comment still gets none (SF-WAIT-REASON-NO-ROUND-1, now smaller).
3. The hourly run does not step a job with the owner's label, so the mark
   stays after GitHub answers. Not fixed here: SF-OWNER-FLAG-NO-RUN-1 and
   design section 14.1 have the case.
4. A failed read can lose the owner's acceptance of a risk. Not fixed here:
   SF-RISK-ACCEPT-FAILED-READ-1, which came with the merge of main, has the
   case, and SF-READ-WAIT-OLD-REASON-1 names it.

Mutation checks of the round: 19 applied, 19 caught. Three survived at first.
One showed a missing test, which is there now. Two conditions could never
matter, so they are out of the code. The checks include: "goes on by itself"
with labels that nobody read, and a label problem with no status write.

**Merge with SF-DONE-MEANS-INTAKE-1, SF-PC-WORKER-FOLDERS-1 and
SF-RUNNING-WORKER-NO-END-1** (2026-12-25).

- Each status write that starts from the old comment keeps the read wait fields
  of this item and the item rule of SF-DONE-MEANS-INTAKE-1. The sentences for
  another item are dropped, and a title that was not read drops nothing. That
  now includes the write for labels that do not fit, and the end of a read wait.
- The step `store-done-means` does not run while a read fails or while the mark
  is there. It runs after `end-read-wait`.
- On the PC, a read wait and a worker folder that must stay each stop a start.
- A worker past its limit shows in the first run whose reads all work. The
  failed reads before it never make the job wait for the owner.
- With no labels read, a status comment that shows a wait for the owner stays
  as it is. A test of SF-DONE-MEANS-INTAKE-1 counted a failed read there. It
  has the new rule, with a comment.

Mutation checks of the merge: 5 applied, 5 caught. They include: a title that
was not read taken as another item, and sentences stored while a read fails.

**Merge with SF-STATUS-NO-ITEM-1 and SF-CI-CALLED-FILES-1** (2026-12-25).

- The title comes first. While the title has no item ID, no step writes the
  status comment, also when a step fails beside labels that do not fit. A run
  whose reads all work only takes an old count and a mark away (the review
  below).
- The app does not show an old read wait while a job waits for its title. The
  reason of the title shows in Your actions.
- A title that GitHub did not give is a failed read. The status comment that is
  there now holds its count, with its item and what "done" means. Before this,
  the writer refused the status with no item ID, so the count stayed as it was
  and the mark never came. With no status comment, nothing is written.
- A read wait writes over the reason of a risk doubt. The end of the read wait
  accepts nothing: the job waits with the doubt again, and the next removal by
  the owner accepts it. After a changed title that reason names the change. No
  words of a read wait hold a sentence that the acceptance looks for. The
  second removal stays in SF-RISK-ACCEPT-FAILED-READ-1.
- A called workflow file that GitHub did not give is a read of the merge proof.
  The guard refuses it as Not known, and the job waits for the owner. The end
  of a read wait changes nothing there.

Tests: whole runs with the lock and with no lock for each of these, and tests
of the step table, of the words and of the app. A test of the step table named
a failed read of the job ticket beside labels that were read. That cannot be,
so it names the branch now. The job ticket in the read wait tests of the app
has a title with an item ID now.

Mutation checks of the merge: 6 applied, 6 caught. One survived at first (the
failed read before the title), and a test of the step table now holds it.

**Review of a4b2f179** (2026-12-25, FIX FIRST, one finding).

- **The finding.** A wait for the title whose reads all work wrote no status, so
  the old count stayed. After that wait, one failed read made the mark at once,
  and the reason said that each run since the first day failed.
- **The rule** (design section 14.1). A run whose reads all work never leaves a
  count. When its step writes no status, the run takes the count, the first
  time and the mark away in one last status write (`Get-SfReadCountReset`). The
  item, the state, the round, what "done" means, and a shown wait for the owner
  stay. The reason of a failed read becomes the reason of the step.
- **The same fault in other places.** Each of these left the count, and the one
  rule now corrects them: a question to the decider that GitHub did not
  confirm, a guard decision on a head commit that moved, and a wait for the
  owner that the status comment shows beside an old count.
- **Where a count can stay.** A run that could not read the comments, or that
  did not see its own comment in the list, did not read all of the job. A run
  that lost the lock writes nothing: the run that holds the lock reads the job
  itself. A status write that failed leaves the count, and a later run tries
  again. When the comment shows a wait for the owner and the label is off, the
  write waits for the next step, so the removal by the owner still counts.

Tests: whole runs with the lock and with no lock: two failed runs or the mark
before the title wait, with good or failed reads in its first run, a stop before
each write, no second write, the owner wait, the failed write and the moved
head. One test of the decider and one of the title wait held the old rule. Both
have the new rule, with a comment.

Mutation checks: 24 applied, 24 caught. Three of the 24 needed a new test first:

- A write that failed is not sent again by the same run.
- A failed read of the start script keeps the count.
- A question to the decider that GitHub did not confirm also ends an old wait
  for the owner that the status comment shows. Real runs reach that state: one
  run finds a failed read and an edited end record, so the job waits for the
  owner beside the old count. Then the owner deletes the record and removes the
  label, and the dispatch gets HTTP 502.

**Review of 617a7142** (2026-12-26, FIX FIRST, one low finding).

- **The finding.** With no item ID in the title, a stop of the job writes only
  the label. When GitHub refused the comment about the title, the step failed,
  the stop wrote no status, and the old count stayed.
- **The rule.** `Stop-SfCoordinatorJob` looks at what the stop itself writes. If
  it has no status to write, it takes the count, the first time and the mark
  away (`Clear-SfCoordinatorReadCount`, which the run also uses after a step).
  So the three callers have the rule: a step that failed, the step limit, and
  the lock notes that reached their limit.
- **A stop whose own status write failed** gets no second write. GitHub can have
  accepted the first one, and the old text would take the reason of the stop
  away. The count stays until a later run whose reads all work.
- **A stop that did nothing** (it threw, or it could not read the comments) did
  not read all of the job, so the count stays there too.
- **Two notes**, now in design section 14.1: a removal of the label between the
  read and this write does not count, and a write that fails in each run also
  posts the claim and the release each time.

Tests, with the lock and with no lock: the three kinds of stop, a stop before
each write, no second write, the write that fails in and after a stop, and a
label repair that fails. The test with a wrong title and wrong labels held the
old rule. It has the new one, with a comment.

Mutation checks: 10 applied, 10 caught. They are: the stop takes nothing away;
the rule left out for each of the three kinds of stop; a second write after a
stop that wrote its status; the old read kept after the step limit, and after a
failed step; the wrong reason; a failed write that nothing catches; and a run
line with no sentence about that write.

**Review of bda2da90** (2026-12-26, FIX FIRST, one low finding).

- **The finding.** A stop at Merged also had no status to write. The run then
  gave the reason of the title, also when the title was correct. The next runs
  kept that false reason.
- **The cause is wider than the stop.** The job status schema refuses each new
  status document at Merged with no merge record, at Stopped with no item ID
  in the title, and with a work type label that is no work type key.
- **The rule.** The step table then writes the wait on the status comment as it
  was: its item, state and merge record stay. The reason is the one of the
  stop, `needsOwner` is true, and the count goes away. The next runs keep it.
- **Where a stop still has no status to write** (design section 14.1), and the
  reason that the owner gets:

| State | Title | Status comment | Reason |
|---|---|---|---|
| To sort, Ready, Building, Review, CI | no item ID | any | the title |
| Merged | no item ID | does not show the merge | the title (section 4) |
| Merged; Stopped with no item ID; a wrong work type label | any | none, or not readable | no count is there; the run's line gives the stop |

- **The stop takes the words of the title only when the read job has
  `noItemNote`.** Else it takes its own reason.

The other places that pick a reason when a step wrote no status:

- **A part of the job that nobody can read**, at Merged and at Stopped with no
  item ID: the run wrote "could not write the status comment" there. It now
  writes the true cause.
- **To sort, Merged and Stopped with good reads:** the count went away, but the
  words of the failed read stayed. The reason is now the one of the wait.
- **The label is off at Merged or Stopped:** the comment showed the
  old wait for ever. The next run that steps the job ends it.
- **A title with no item ID, and a guard decision on a head commit that moved**,
  after the owner ended an old wait: the count stayed. It now goes away.

Each path that ends a run with a count over 0, traced again: a failed read;
comments that GitHub did not give; a run that did not get the lock or lost it;
the time limit before a read; a status write that failed; and a stop that threw
before it read the job. A later run whose reads all work takes the count away
in each case. At Merged and Stopped that run is one for an event of the job
(SF-READ-WAIT-END-MERGED-1).

Changed in another item: SF-MERGED-HAND-LABEL-1 now says what is left of it.

Tests: whole runs at Merged and Stopped, with the lock and with no lock, for a
write that fails one time, a part that nobody can read, and the limit of the
lock notes. Each looks at the reason, at two more runs, and at the removal of
the label. The step table test has each state, with both titles and with the
label on and off. The test of the count at To sort, Merged and Stopped held the
old reason. It has the new one, with a comment.

Mutation checks: 22 applied, 22 caught. Two were not caught at first, and each
got a test: a worker start that stayed beside a refused status document, and a
late comment beside a title with no item ID. A third one had no effect. It
showed a line that did nothing, and that line is gone.

**Check of 7ec5ceaa** (2026-12-26, two lines to fix).

- **The sentences of what "done" means.** `Copy-SfStatusWithReadWait` kept them
  when the title was read and has no item ID. Design section 4 says that such a
  title drops them, and `DoneMeans.Tests.ps1` failed. The condition is gone, and
  the step table test of the stops holds the rule of the design. The mutation
  that puts the condition back is caught by `DoneMeans.Tests.ps1`. It takes the
  place of the opposite mutation in the 22 above.
- **The one exception** is `Get-SfReadCountReset`. Its write is not about the
  item, so the item and the sentences stay. Design sections 4 and 14.1 say so.
- **The gate for merge calls** refused a method call that is not on its list.
  The step table now makes a new list of actions. The gate did not change.
- **New item: SF-OWNER-WAIT-ENDED-BY-1.** At Merged and Stopped, and in a wait
  for the title, a wait that the comment shows ends when the label is off. No
  code checks who took the label off.
