# SF-CLOUD-WORKER-NOISE-1: each cloud start leaves a claim comment and a start label on the job ticket

**DONE 2026-12-30.** PR: fix/sf-cloud-worker-noise-1-the-start-label-comes-off-first. Filed 2026-12-04 by SF-WORKER-START-CLOUD-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CLOUD-WORKER-NOISE-1** | 2026-12-30. **The start label of a worker comes off before another label goes on, and a finished job ticket has none** |

## What it is

Design section 7 (How a worker starts), the place `anthropic-cloud`. For
each start of a cloud worker the coordinator writes the label
`start:<kind>`, and each run that sees a free start record posts one claim
comment. Nothing removes them. After three rounds a job ticket can hold
three or more claim comments, and the start label stays after the job
merged.

No part reads them as state, so no job moves wrong. But the owner reads
the job ticket, and each comment adds to the list that every coordinator
run reads.

A cost in runs, not verified: each remove of a label makes an `unlabeled`
issue event. When the trigger of the cloud worker task takes every issue
action, that event can start one more session, which finds nothing to
start. The coordinator removes the old start label at each later start,
and this item adds one more remove. Count the runs in the sandbox, with
the trigger on `labeled` only and on every action.

What to build: the coordinator removes the start label when it reads the
end record of that worker. The claim comments stay, as the record of which
run started the worker, or the app hides them: this item decides which and
says why in `docs/design.md` section 7.

## What it must prove

- A Pester test: after the end record of a cloud worker, the next
  coordinator run removes the start label, one time.
- A kill-resume test at the remove.
- A test that a running cloud worker keeps its start label: the repair of
  SF-WORKER-START-CLOUD-1 must not write it again after the remove.
- A sandbox measurement in `factory-sandbox`: the count of sessions that
  one remove of a start label starts, for each of the two trigger choices.
- A mutation check for each rule.

## Measured (2026-12-30)

In `factory-sandbox-public`, job ticket 11, two rounds. The trigger
`issues.labeled` with the filter `issue.labels` in `start:builder` reads the
labels that the issue has, not the label of the event.

| Label event | Sessions |
|---|---|
| `start:builder` added | the builder of round 1 |
| `factory:review` added | 1 more builder |
| `start:reviewer` added | the reviewer, and 1 more builder |
| `factory:building` and `round:2` added | 2 more builders and 2 more reviewers |
| `start:builder` removed | none |
| `start:builder` added again | a builder, and 1 more reviewer |

In total 4 builder sessions and 3 reviewer sessions too many. Each ended after
about 25 seconds and did no work. The removal of a label starts no session
with this trigger. A trigger on every action was not measured: the guide of
the tasks names `labeled` only.

The job ticket closed as Merged with `start:builder` and `start:reviewer`
still on it. The merge command has its own label write.

## Done (2026-12-30)

- **The rule.** A start label is needed only while a worker runs that no run
  claimed. One function gives that answer (`Get-SfNeededStartLabel`). The
  repair and the new removal both read it, so they never undo each other.
- **The place.** The coordinator removes a label that no worker needs directly
  after its read of the job, before the step table. The label write does it
  again before the add, for a removal that GitHub refused and for a stop.
- **The start label of the Copilot cloud agent** follows the same rule.
- **A finished job.** The coordinator and the merge command (also in the merge
  workflow) remove every start label before they add `factory:merged`. At
  Stopped, the next run removes them. The other labels stay as the history of
  the job. The app reads them on a closed job ticket.
- **The claim comments stay.** The start command reads them, so they are not
  only noise.
- **No change** to the guard, to the merge proof or to a schema.
- **Documents.** Design sections 4, 5 and 7, `docs/architecture.md` and
  `src/routines/README.md`. `docs/owner-actions.md` says nothing about start
  labels, so it did not change.

**Tests.** The model of GitHub in `Coordinator.Tests.ps1` now counts the
sessions that each added label starts. The two measured rounds give 4 sessions
for 4 starts. Other tests: the order of the label writes, the claim during a
run, the claim of a stranger, the Copilot cloud agent, two starts in one step,
a refused removal, a failed read, Merged and Stopped. Kill-resume tests stop
the coordinator at each write of two lives, and the merge command at each
write after the merge. Two old tests of SF-WORKER-START-CLOUD-1 changed: a
start with an old label now has one more removal.

**The review found:** a worker whose state is Not known lost its start label.
It now keeps the label until a run claims it. The merge command now says when
GitHub refuses the removal of a start label.

**Also in this branch, documents only:** the owner's rule on newer models in
SF-MODEL-CHOICE-1, and the order of SF-MODELS-5-6-1 on the board.

**Mutation checks:** 25 applied, 25 caught, and 4 more after the review. They break the need of a label (the
claim, the end of the worker, a work type that is not known, the exact names),
the two places of the removal in the coordinator and their order, the failed
read, Merged, Stopped, and the removal, its order and its failure in the merge
command.

**Left, each as its own item:**

- SF-CLOUD-WORKER-NOISE-2: the count in the sandbox after this change, with
  the double start of the two reviewers.
- SF-CLOSED-START-LABEL-1: a job ticket that a person closes by hand can keep
  its start label.
