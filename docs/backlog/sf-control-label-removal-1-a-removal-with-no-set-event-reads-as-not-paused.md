# SF-CONTROL-LABEL-REMOVAL-1: another account's removal of the pause label reads as not paused when no event set the label

**DONE 2026-12-24.** PR: fix/sf-control-label-removal-1-a-lone-removal-is-not-known.
Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1 (review round 2). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CONTROL-LABEL-REMOVAL-1** | 2026-12-24. **When another account removed the pause label and no event shows who set it, the pause is Not known, and a later answer of the owner to a stop always counts** |

## What is wrong

`Get-SfControlLabelState` reads the pause and the release stop from the
events of the control issue. It walks the events and holds a removal by
another account against that account only when an earlier event shows that an
owner set the label. If the events hold only the removal, by an account that
is not an owner, the answer is off (`$false`), and the guard and the
coordinator go on. Measured 2026-12-24 on the function with one planted
event.

A removal proves that the label was on. Nobody can say who set it, so the
answer is Not known (CLAUDE.md hard rule 13). It is not verified that GitHub
can give such a list. The review of SF-OWNER-LABEL-RULE-1 found the same gap
in the owner wait, and that item closed it there.

The rule of the pause is not the same as the rule of the owner wait: only an
owner's label counts as a pause. So the fix is not a copy of
`Get-SfOwnerWaitState`.

**A second place reads a removal too strictly.** `Get-SfOwnerLabelRemovedTime`
(`Private/mergecommand/MergeWorkflow.ps1`) answers Not known at the first
removal by an account that it cannot read, also when an owner removed the
label after it. The decider's rules read that answer, so a later removal by
the owner does not free the job. A later own removal by an owner is a clear
answer, and it must count. Found by reading, 2026-12-24.

It has three readers (corrected in the build: the first text said that the
ask for a merge workflow reads it in two places):

- the decider's series (`Get-SfDeciderSeries`, `DeciderAsk.ps1`);
- the count of the lock notes (`Get-SfLockNotKnownReport`,
  `CoordinatorRun.ps1`; SF-LOCK-UNKNOWN-1);
- the ask for the merge workflow (the action `ask-merge-run`,
  `CoordinatorRun.ps1`; SF-MERGE-WORKFLOW-1).

## What it must prove

- The design first (section 4, The control issue): what a removal with no
  event that set the label means.
- A test of every sequence of up to 4 events with every author, as in
  `tests/unit/JobLabelRules.Tests.ps1`: a removal by an account that is not
  an owner, with no event before it that set the label, is never off.
- An owner's own removal after each of those sequences gives off, except when
  an event of the label has a Not known author. That case stays Not known,
  as before: to make the guard less strict is the owner's decision
  (SF-CONTROL-LABEL-AUTHOR-1). Changed in the build: the first text asked for
  off after every sequence.
- The same sequences for `Get-SfOwnerLabelRemovedTime`: an owner's own
  removal that comes last gives its time, whatever came before it. A last
  removal by an account that cannot be read is Not known.
- A mutation check of each new rule.

## Done (2026-12-24)

**What changed.**

- The pause and the release stop (`Get-SfControlLabelState`): a removal by an
  account that is not an owner is Not known when no event shows that the label
  was on. This is also so after an older removal. It stays Not known until an
  owner's own event. The design has each case (section 4, The control issue).
- The owner's answer to a stop (`Get-SfOwnerLabelRemovedTime`): an owner's own
  removal counts, whatever came before it. A removal by a Not known author
  with no owner's removal after it is still Not known.
- The design no longer says that the owner can clear every Not known pause.
  No sentence of the app, the guard or the step table says it.
- No schema changed.

**Nothing of the guard is less strict.** The old and the new function gave
their answers for the same 1555 sequences (up to 4 events; owner, another
account, Not known author), with the label on and off. With the label off, 55
answers changed from off to Not known. No other answer changed. For the
owner's answer to a stop, 167 changed, from Not known to the time. In each of
them an owner's own removal came after each removal by a Not known author.

**What each reader does with the changed answer.**

- The decider's series: it starts at the owner's removal, and the coordinator
  asks one new question. A question and a run after that removal count, so a
  later run asks nothing. A removal by a Not known author that comes last is
  still a failed read. Another read that fails after the owner's removal goes
  on with the same count of failed reads.
- The count of the lock notes: only the notes after the owner's removal count.
  The job starts its builder once. With a removal by a Not known author that
  comes last, the job waits for the owner with all notes counted.
- The ask for the merge workflow: a run that ended before the owner's removal
  does not stop the job, and one dispatch goes. An open run makes the job
  wait. A run that ended after the removal stops the step. No second dispatch
  goes in these two cases.

**The way out.** The owner sets the label and removes it, and the pause is
off. A test drives a whole run of a target that was never paused, with old
events of other labels and a pause label that another account set and
removed: its builder starts.

**Tests** (first, and each new rule failed before the code): each sequence of
up to 4 events with 4 authors (4681) for both functions
(`tests/unit/JobLabelRules.Tests.ps1`); proof cases and whole guard answers
for both labels (`MergeProof.Tests.ps1`); the decider's series
(`DeciderAsk.Tests.ps1`); whole coordinator runs for the pause, the lock notes
and the decider, and the merge workflow action alone
(`Coordinator.Tests.ps1`).

**Mutation checks: 13 applied, 13 caught.** The pause: no rule for a removal
that no event explains; no rule for a removal of an owner's label; the new
condition inverted; each removal by another account counted; an owner's event
that clears nothing; the answer at the end removed; a Not known author
ignored; an owner's removal that clears a Not known author. The owner's
answer: the old rule; a removal by a Not known author ignored; an owner's
removal that does not count after one; no Not known answer; the first owner's
removal in place of the last.

**Not verified.** If GitHub can give such lists, and the shape of an
`unlabeled` event (SF-OWNER-LABEL-SANDBOX-1).

**Left, as its own item.** SF-CONTROL-LABEL-AUTHOR-1: a pause event with a
Not known author leaves the owner no way out by the label.
