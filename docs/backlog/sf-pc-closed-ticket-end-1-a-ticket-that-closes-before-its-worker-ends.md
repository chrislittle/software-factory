# SF-PC-CLOSED-TICKET-END-1: a job ticket that closes before its PC worker has an end record is read by no run

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDERS-1. Kind: code.

> **Open board** | Open work | 147 | **SF-PC-CLOSED-TICKET-END-1** | **When a job ticket closes while its PC worker runs, nothing stops the worker, writes its end record or deletes its folder** |

## What is wrong

Traced in the code on 2026-12-24, not measured in a run. The PC command reads
the status of a worker only for an open job ticket
(`Read-SfCoordinatorOpenIssues` in `Invoke-SfPcWorkerRun`). When a person
closes the job ticket while the worker runs, no later run reads that worker:

- nothing stops the worker;
- a worker that ends with no end record never gets one;
- its folder and its clone stay on the PC. Each run says "The job ticket is
  closed, and it has no end record of the worker."

## What it must prove

- `docs/design.md` says what happens to a PC worker whose job ticket closes.
- A test: a closed job ticket with a start record, a claim and no end record.
  The worker stops or ends by that rule, and the clean-up then deletes its
  clone.
- The reads stay few: the worker folders on the PC name the job tickets.
- A mutation check for each rule.
