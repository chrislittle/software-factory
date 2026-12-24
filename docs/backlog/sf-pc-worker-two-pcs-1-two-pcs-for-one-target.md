# SF-PC-WORKER-TWO-PCS-1: a second PC with the PC task for one target reads the workers of the first as ended

**OPEN.** Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: code.

> **Open board** | Open work | 66 | **SF-PC-WORKER-TWO-PCS-1** | **With the PC task on two PCs for one target, the second PC reads the first PC's worker as Not known and cannot stop it** |

## What it is

The PC command (`Invoke-SfPcWorkerRun`, design section 7, How the PC
command works) supports one PC for each target. The status script reads
the processes of the PC that runs it. A worker on another PC is not there,
so after the 15 minutes of the claim, the status script answers
`not-running`, and the command writes the end record `failed` while that
worker still runs.

The Your actions line tells the owner to make the task on one PC only.
Nothing checks it.

## Note from SF-PC-WORKER-FOLDER-MOVE-1 (2026-12-24)

The false end record is gone. The second PC has no folder with the winning
claim, so it reads the worker as Not known and writes nothing. It also
cannot stop that worker, and its line does not name the other PC. A claim
that names its PC is still to build.

## What it must prove

- The claim line or the worker record names the PC that started the
  worker, in a form that names no person and no host that somebody else
  owns (CLAUDE.md hard rule 11).
- The command reads the status only of the workers that its own PC
  started. A test: a claim from another PC gives no status read and no end
  record.
- A worker whose PC never runs again still ends: the time limit of the
  work type (SF-WORKER-TIME-LIMIT-1) or the owner reads it, and a test
  shows which.
- A mutation check for each rule.
