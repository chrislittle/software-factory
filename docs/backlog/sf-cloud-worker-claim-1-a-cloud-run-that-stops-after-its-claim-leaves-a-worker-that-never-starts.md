# SF-CLOUD-WORKER-CLAIM-1: a cloud run that stops after its claim leaves a worker that never starts

**OPEN.** Filed 2026-12-04 by SF-WORKER-START-CLOUD-1. Kind: code.

> **Open board** | Open work | 113 | **SF-CLOUD-WORKER-CLAIM-1** | **A cloud run that stops after its claim leaves a job that waits with no worker and no reason** |

## What it is

Design section 7 (How a worker starts), the place `anthropic-cloud`. Each
run of a cloud worker task posts a claim comment on the job ticket before
it starts the worker. A later run that finds the claim starts nothing. A
claim is never taken over: a takeover could start a second worker beside
one that still runs.

So a run that stops after its claim, and before its end record, leaves a
start record with a claim and no worker. The same is true for a session
that Anthropic's cloud ends in the middle of its work. The job waits. The
time limit of the work type would end the wait (design section 14.3), and
it is not built (SF-WORKER-TIME-LIMIT-1). Until then the job waits with no
end, and the status comment gives no reason.

A second case with the same result: the label event starts no run, or the
run stops before the command. GitHub drops an event past the hourly caps
(the cloud scheduled tasks page, read 2026-12-04), and the download of
PowerShell can fail. Then the job ticket has the start record and the
start label, and no claim. No later event comes, so nothing starts the
worker, and the job waits in the same way.

What to build, after SF-WORKER-TIME-LIMIT-1: the coordinator reads the
time of the claim. A start record whose claim is older than the time limit
of the work type, with no end record, reads as a failed worker. The status
comment says so in plain words.

## What it must prove

- Pester tests with two jobs whose claim times differ: the claim inside
  the time limit is a plain wait, and the claim past it reads as a failed
  worker.
- A start record with no claim, and a claim with no time, are Not known:
  never a pass and never a fail.
- A kill-resume test: the run is stopped after the claim, and the next
  coordinator run after the time limit ends the job in one correct state.
- A start record with its start label and no claim, older than the time
  limit, reads as a failed worker too: a Pester test, with a second job
  inside the limit that only waits.
- A mutation check for the compare of the two times.
