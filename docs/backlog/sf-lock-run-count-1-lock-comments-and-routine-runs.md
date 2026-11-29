# SF-LOCK-RUN-COUNT-1: each claim and release is a comment, and comment events may start more coordinator runs

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1 (review round 1). Kind: probe and design.

> **Open board** | Stage 1: pieces | 36 | **SF-LOCK-RUN-COUNT-1** | **Each lock comment may start one more coordinator run, against the limit of 100 runs an hour** |

## What it is

The coordinator lock (design section 5) is made of comments on the lock
issue: each run posts a claim, and the winner posts a release (and may
claim again). Every label the coordinator writes is itself an event that
starts a run (design section 5, Limits).

Whether a comment on the lock issue also starts a coordinator run is not
verified: it depends on which GitHub events the routine's trigger takes. If
it does, each run makes one to three more runs, and the account limit of 100
runs an hour (the routines documentation, read 2026-11-28) can be reached
by a few jobs.

## What it must prove

- A measurement in `factory-sandbox`: whether a comment on the lock issue
  starts a coordinator run, with the trigger set the routine README names.
- If it does: the trigger or the run stops a comment event on the lock issue
  from starting a run, and `docs/design.md` section 5 says how.
- The runs for one job from intake to merged, counted on the first batch
  (SF-FLOWS-1, probe 6 of SF-ROUTINE-PROBES-1).
