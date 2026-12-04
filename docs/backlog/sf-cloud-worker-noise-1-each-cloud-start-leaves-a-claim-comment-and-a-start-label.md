# SF-CLOUD-WORKER-NOISE-1: each cloud start leaves a claim comment and a start label on the job ticket

**OPEN.** Filed 2026-12-04 by SF-WORKER-START-CLOUD-1. Kind: code.

> **Open board** | Open work | 114 | **SF-CLOUD-WORKER-NOISE-1** | **A job ticket keeps the claim comments and the start label of each cloud worker after the worker ended** |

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
