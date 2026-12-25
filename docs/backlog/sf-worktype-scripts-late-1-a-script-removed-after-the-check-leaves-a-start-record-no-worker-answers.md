# SF-WORKTYPE-SCRIPTS-LATE-1: a script removed after the coordinator's check leaves a start record that no worker answers

**OPEN.** Filed 2026-12-16 by SF-WORKTYPE-SCRIPTS-GATE-1. Kind: code.

> **Open board** | Open work | 75 | **SF-WORKTYPE-SCRIPTS-LATE-1** | **A start script removed after the coordinator's check leaves the job at "The builder runs" until its time limit** |

## What it is

SF-WORKTYPE-SCRIPTS-GATE-1 made the coordinator read the start, status and
stop script of a work type before it writes a start record (design section
5, The scripts check before a worker start). The part that runs the start
script reads the script again later, from the default branch: the PC
command (`Invoke-SfPcWorkerRun`), the cloud start (`Invoke-SfCloudWorkerStart`)
and the Copilot start (`Invoke-SfCopilotAgentStart`).

If a commit removes or renames the script between the two reads, that part
cannot read it. It writes no end record: the PC command writes a line for
its own run, and the event start answers "Not known". The start record then
stays with no end record, and the job shows "The builder runs" until a
worker time limit ends the wait. That limit is one day by default
(SF-WORKER-TIME-LIMIT-1).

The window is short: one coordinator step to one worker start. A change to
a script is a change under `.factory/`, so it gets the security pass.

## What it must prove

- A decision first, in design section 7 (How a worker starts): does the
  part that runs the start script write the end record with `failed` when
  the start script it was given is gone, or does the worker time limit
  (SF-WORKER-TIME-LIMIT-1) end the wait?
- A Pester test for each part that runs a start script: a start record
  whose start script is not on the default branch ends with one state that
  the step table reads (failed, or past the time limit), never a running
  worker with no end.
- A read that GitHub does not answer stays Not known, never "gone".
- A mutation check for each rule.
