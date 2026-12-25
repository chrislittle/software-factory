# SF-PC-WORKER-STOP-RACE-1: a stop in one PC run during the start in another can leave a worker that runs

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDER-MOVE-1 (it was there before that branch). Kind: code.

> **Open board** | Open work | 147 | **SF-PC-WORKER-STOP-RACE-1** | **Two PC runs at once: one can write the end record failed for a stopped job while the other starts its worker** |

## What it is

Traced, not measured. Two runs of `Invoke-SfPcWorkerRun` work at the same
time on one PC, for example the scheduled task and Run now.

1. Run A won the claim. It read the labels after the clone, and the job was
   not stopped.
2. The owner sets `factory:stopped`.
3. Run B reads the job ticket and runs the stop script. No worker process
   began yet, so the script answers `not-running`. Run B writes the end
   record `failed`.
4. The start script of run A starts the worker.

The worker then runs and can push for a stopped job. It has its end record,
so no later run stops it. The time between step 1 and step 4 is a few
seconds.

## What it must prove

- A stop script that answers `not-running` for a claim younger than the
  grace time (`ClaimGraceSeconds`) does not end the wait for good: a test
  that starts the worker after the stop script of the other run, and a
  later run that stops it.
- A stopped job whose run ended before the start still gets its end record,
  at the latest after the grace time: a test.
- A mutation check for each rule.
