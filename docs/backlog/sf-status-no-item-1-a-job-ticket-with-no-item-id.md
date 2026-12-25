# SF-STATUS-NO-ITEM-1: a job ticket whose title gives no item ID waits for the owner with no reason the owner can read

**DONE 2026-12-24.** PR: fix/sf-status-no-item-1-the-owner-sees-the-reason. Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-STATUS-NO-ITEM-1** | 2026-12-24. **If the title of a job ticket has no item ID, one comment and the app tell the owner why the job waits.** |

## What it is

The coordinator reads the backlog item ID from the job ticket's title
(`<ITEM-ID>: <words>`, SF-COORDINATOR-1). The job-status schema requires the
item ID, so with no ID the status document cannot be written. The step
table then makes the job wait for the owner (the needs-owner label), but no
status comment says why: the owner sees the label and no reason.

The reason has to reach the owner some other way: for example a plain
comment from the coordinator, or the item ID read from the issue text that
names the item file (design section 4).

## What it must prove

- A Pester test: a job ticket with no item ID in its title gets a sentence
  the owner reads, "Not known: the job ticket names no backlog item.", and
  no worker starts.
- A mutation of the new rule makes that test fail.

## Done (2026-12-24)

The cause was still there: with no item ID the schema refuses the status
document, and the job got only the label `factory:needs-owner`.

- The coordinator writes one plain comment on the job ticket, with the
  sentence of this item and the two steps of the owner. Then it sets the
  label. The text is fixed and holds no text from the title. Design section 4,
  A title with no item ID, has the rules and the choice against a new schema
  version.
- The comment is found by its mark, from a coordinator source only. No run
  writes a second one: after a stop, after a lost answer, and when GitHub
  counts the comment and does not list it yet.
- No worker starts, and the coordinator asks no decider.
- After the owner corrects the title and removes the label, the job goes on.
  The comment stays, and its text says when it no longer applies.
- A job ticket or a title that GitHub did not give is a failed read.
- The app gives the same sentence in Your actions and in the job panel, from
  the title.

**Tests.** `Coordinator.Tests.ps1` (both lock choices, a stop before each
write, a lost answer, a late list, a refusal, the corrected title),
`StepTable.Tests.ps1`, `tests/js/app.test.js`, and the shared fixture
`tests/fixtures/job-ticket-titles.json`. One app test got a title with an
item ID, because a title with none is now a reason of its own.

**Mutation checks.** 34 applied, 34 caught: 29 in the module and 5 in the app.
They cover the order of the comment and the label, the comment and the label
when each is there already, the trusted author, the mark, the count and its
10 minutes, each row of the step table, the empty title, the 4xx answer, the
lost answer, the second POST in one run, and the rule of the app.

**Full suite** (2026-12-24, with main merged in): 7895 passed, 0 failed, 3
skipped, and all 11 node test files passed.

**Left out.** No sandbox run was made. SF-NO-ITEM-SANDBOX-1 holds the facts
about GitHub that are not verified.

### Review round 1 (2026-12-24)

The independent review said FIX FIRST: 1 to fix and 4 notes. All are fixed.

- **To fix.** After the owner solved an older reason X and the title lost its
  item ID, the step table and the app went on to give X. The reason of the
  title now comes first in both. A stopped or merged job keeps its stored
  reason. The list `reasons` in the shared fixture holds both sides to one
  order. The coordinator test runs the three runs with both lock choices, with
  and without the comment there already, and then the corrected title.
- **Note a.** The tests of this item moved above the comment block of
  SF-TEST-RECORD-WRITER-1.
- **Note b.** An empty title that GitHub gave names no backlog item, so the
  owner is told. Only a title that GitHub did not give is a failed read.
- **Note c.** Spaces before the item ID do not count in the module, as in the
  app snapshot. The shared fixture holds both, and the title after the snapshot.
- **Note d.** The row of the step table in the design names the states right.
- **Found on the way.** The app gave the reason of the title for a stopped
  job. It does not now, as in the step table. The titles of the jobs in
  `schemas/samples/app-snapshot.json` and in the example data of the demo mode
  had no item ID, so the app gave the reason of the title for them. The titles
  of the jobs that have a status document now start with their item ID.

**Mutation checks of round 1.** All were run again, with the new rules: 42
applied, 42 caught (32 in the module, 10 in the app).

**Full suite of round 1** (2026-12-24, with main merged in): 8338 passed, 0
failed, 3 skipped, and all 14 node test files passed.

### Review round 2 (2026-12-25)

The second check said SHIP, with 2 low notes. Both are fixed.

- **A title that is only a time.** `ConvertFrom-Json` gives a title that is
  only an ISO time as a `[datetime]`, so it was a failed read, and the owner
  was never told. It now names no backlog item. A title that GitHub did not
  give (`$null`) stays a failed read. The app snapshot writes such a title as
  text with no item ID, so the app gives the same reason: a test holds it. The
  decider skips it. No other reader needed a change.
- **A merged job in the app.** The app gave the reason of the title when the
  status comment shows the merge, or cannot be read, and the owner set the
  label by hand. It does not now, as in the step table. Five new cases in
  the shared fixture hold both sides.
- **Found on the way.** For that job the step table makes a status document
  that the schema refuses. This was there before this item.
  SF-MERGED-HAND-LABEL-1 holds it.

**Mutation checks of round 2.** 8 applied, 8 caught: 3 in the module and 5 in
the app. One in the app survived first (a stored reason at Merged beside a
status comment that shows CI). The fifth new case catches it.

### Review round 3 (2026-12-25)

The third check said SHIP, with 2 notes. Both are closed. No product code
changed.

- **The order of two rules.** Main brought SF-OWNER-LABEL-RULE-1: a wait that a
  worker removes comes back, with a reason in the status comment. A title with
  no item ID comes before that rule, and no test held the order. One test in
  `Coordinator.Tests.ps1` now holds it, with both lock choices. The label comes
  back, there is no second comment and no worker, and the reason is the reason
  of the title.
- **The design.** The owner wait rule said that the coordinator writes the
  status comment each time. It now says what happens for a title with no item
  ID.

**Mutation checks of round 3.** 1 applied, 1 caught: the owner wait rule first.

### Review round 4 (2026-12-25)

A review found a fault with SF-INTAKE-READY-1, which main brought. A job at To
sort waited with a doubt about the risk, and then its title lost the item ID.
The owner corrected the title and removed the label, as the comment says. The
next run read that as "the owner accepts a normal risk". So a builder started
with no risk label, and the job got no security pass.

- **The rule** (design section 4, The decider is not sure of the risk). A
  change of the title accepts nothing until the reason in the status comment
  names it. Round 5 removed a time window from this rule.
  The job waits again with the doubt and the time of the change. The next
  removal by an owner accepts the risk.
- **Why the reason and not the time of the status comment.** The coordinator
  writes no status that is there already, so a wait with the same words would
  keep its old time, and the owner could never accept. The coordinator also
  writes the status after a stranger removes the label, so a new time does not
  show that the owner read the doubt.
- **The source.** GitHub's page "Issue event types" lists `renamed` for issues
  in the REST API for issue events. The page was read 2026-12-25 from its
  source in `github/docs`
  (`content/rest/using-the-rest-api/issue-event-types.md`), because the
  proxy blocks docs.github.com. No sandbox run measured it
  (SF-NO-ITEM-SANDBOX-1). `Read-SfJobIssueEvents` keeps each event, and the
  parser of label events skips a `renamed` event and refuses nothing.
- **Other readers of an owner's removal.** The question to the decider, the ask
  for a merge run and the lock notes have the same mix-up. None of them lets
  a job pass a check. SF-OWNER-REMOVAL-REASON-1 holds them. The label rules
  of SF-OWNER-LABEL-RULE-1 and the merge proof do not have it. No rule is less
  strict, and the guard did not change.
- **Note a.** The design now says that the label repair is the one write of a
  state label for a job whose title has no item ID.
- **Note b.** Two whole-run cases for each lock choice: a bad title with an
  eligible answer, and one with the decider workflow on and no answer.
- **Tests.** The title loses its item ID one time and two times, seen by a run
  or not; a stranger removes the label first; a change by another account; a
  change in the second of the answer; one from before; one with no time; a stop
  at each write.


**Mutation checks of round 4.** 15 applied, 15 caught.

### Review round 5 (2026-12-25)

The reviewer found an order that still accepted the risk. The title lost its
item ID and got it back. Then a second equal answer of the decider came, and a
stranger removed the label, so the coordinator wrote the status again. The
answer and the status were then both newer than the change of the title, and
the time window of round 4 hid the change.

- **The rule.** The time window is gone. The newest change of the title always
  counts, and the shown reason must name it. The rule compares with what the
  owner was shown, not with a time.
- **No extra removal for an old change.** The first reason of the doubt names a
  change from long before, so one removal by an owner accepts the risk.
- **A wait from before this change.** If a job ticket already waits with the
  doubt and its title ever changed, the shown reason does not name the change.
  The owner then removes the label one time more.
- **Tests.** The order above and an old change, each with both lock choices.
  The case of round 4 that let a change from before the answer pass now
  expects that the job waits. All five were seen to fail first.
- **Found on the way.** If the title ever changed, and the first run stopped
  between the label and the status, the owner removes the label two times. The
  reason must not name the change while the label is on: an owner who ends the
  wait for the title would then accept the risk. Two tests hold that order.
  SF-RISK-ACCEPT-STOPPED-RUN-1 holds the extra removal.

**Mutation checks of round 5.** 15 applied, 15 caught, with the rules of round
4 again. One test did not hold its rule at first: the case of a title that was
bad from the start passed when the reason named the change while the label was
on. The case now starts with the other facts on, and it catches that.

### Review round 6 (2026-12-25)

SF-OWNER-WAIT-REASON-1 came before this branch. Together they had a fault. The
title was bad before any status showed a wait. The owner corrected it, and a
stranger removed the label. The run that set the label again named the change
of the title in the reason. The owner then removed the label for the title,
and that accepted the risk.

- **The rule.** A run that sets the label again after another account removed
  it does not name the change, as a run that finds the label on. The next
  reason names it, and the removal after that accepts the risk.
- **Tests.** One whole-run test with both lock choices, seen to fail first.

**Mutation checks of round 6.** 1 applied, 1 caught.

### The join with SF-DONE-MEANS-INTAKE-1 (2026-12-25)

SF-DONE-MEANS-INTAKE-1 stores what "done" means at To sort, and a job can wait
for that. The two were traced together.

- **One fault, corrected.** The reason named the doubt about the risk and a
  second doubt, about the intake. It told the owner to set Ready by hand. Then
  a new answer ended the second doubt, and the owner removed the label. That
  accepted the risk, when the sentences were stored already and the title never
  changed. A removal now accepts a risk only when the shown reason says that it
  does. This is stricter than before. The rule came from SF-INTAKE-READY-1.
- **The reason for "done" or for the intake names no changed title.** Only the
  reason that says what accepts the risk names it. So the end of another wait
  never counts for the title.
- **Not sure what "done" means is never accepted by a removal,** with a changed
  title too. A test holds it.
- **The risk of another item** (SF-RISK-ACCEPT-ITEM-1). A new item needs a
  changed title, so the title rule stops this case now. A test holds it. That
  item stays open for an event that GitHub lists late.
- **Tests.** Three whole-run tests, 12 cases. The two cases of the fault were
  seen to fail first. The other ten passed with the joined code.

**Mutation checks of the join.** 19 applied: the 16 of rounds 5 and 6 again and
3 new ones. 18 were caught. One changes nothing alone: the rule that names no
change while the label is on is now in two places, because the line of round 6
also covers it. With both places broken, two tests fail.
