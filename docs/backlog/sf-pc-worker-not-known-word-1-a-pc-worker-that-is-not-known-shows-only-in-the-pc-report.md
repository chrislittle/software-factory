# SF-PC-WORKER-NOT-KNOWN-WORD-1: a PC worker that is Not known shows only in the report of the PC run

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDER-MOVE-1. Kind: code and design.

> **Open board** | Open work | 146 | **SF-PC-WORKER-NOT-KNOWN-WORD-1** | **When the PC command cannot tell if a worker runs, only the report of the PC run says so** |

## What it is

When the PC command cannot find the folder of a worker, or cannot read its
state, it writes no end record (design section 7, How the PC command
works). Its report line says why, and what the owner can post. The report
is in the session of the local scheduled task only. The coordinator still
reads the start record as a builder that runs. So the status comment and
the app show a plain wait, and Your actions does not show the job.

SF-WORKER-TIME-LIMIT-1 and SF-RUNNING-WORKER-NO-END-1 end the wait after
the time limit. Neither shows the reason before it.

## What it must prove

- `docs/design.md` says who writes the word on the job ticket. The PC
  command writes only claims and end records today.
- A job whose PC worker is Not known shows "Not known" and the reason on
  the job ticket or in the app: a test.
- A second run with the same answer writes no second comment: a test.
- A stopped job whose worker the command could not stop says that the
  worker can still push: a test.
- A mutation check for each rule.
