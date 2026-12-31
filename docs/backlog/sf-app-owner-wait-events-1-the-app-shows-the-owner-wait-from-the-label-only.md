# SF-APP-OWNER-WAIT-EVENTS-1: the app does not show an owner wait that another account removed until the coordinator sets it again

**OPEN.** Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1. Kind: code.

> **Open board** | Open work | 93 | **SF-APP-OWNER-WAIT-EVENTS-1** | **Your actions misses a job for up to one coordinator run after another account removed its wait label** |

## What it is

The step table and the guard read who removed the label
`factory:needs-owner` (SF-OWNER-LABEL-RULE-1). The app reads the label only
(`stageOf` in `src/app/index.html`). After an account that is not an owner
removes it, Your actions does not show the job. The next coordinator run sets
the label again, and the app then shows it. The status comment still says that
the job waits for the owner in that time.

The status record in the details of a job has the same gap (`statusRecord` in
`src/app/index.html`, the line "waits for the owner"). It takes the wait from
the label, so it says "no" for such a job until the next coordinator run
(review of SF-OWNER-WAIT-REASON-1).

A read of the issue events for each job would cost the app one more GitHub
read for each open job ticket. The status comment is already read: its field
`needsOwner` can say that the job waits.

## What it must prove

- A node test: a job ticket with no wait label, whose status comment says
  that the job waits for the owner, is in Your actions or is Not known. It is
  never shown as a job that waits for nothing.
- A node test: the status record in the details of a job does not say "waits for the
  owner: no" for that job ticket.
- A node test: after the owner's removal, the app does not show a wait
  forever. The coordinator's next status write ends it.
- A mutation check of the rule.
