# SF-CLOUD-WORKER-STOP-1: a stopped job does not stop a worker in Anthropic's cloud

**OPEN.** Filed 2026-12-04 by SF-WORKER-START-CLOUD-1. Kind: code and sandbox run.

> **Open board** | Open work | 112 | **SF-CLOUD-WORKER-STOP-1** | **A cloud worker of a stopped job continues, and it can still push to the job branch** |

## What it is

Design section 7 (How a worker starts), the place `anthropic-cloud`. The
worker is a session of a cloud scheduled task. The cloud scheduled tasks
page names no call that stops a session from a script
(https://code.claude.com/docs/en/routines.md, read 2026-12-04). So the stop
script of the Claude cloud builder answers `failed`, and its reason tells
the owner to archive the session on claude.ai.

The command `Invoke-SfCloudWorkerStart` starts no worker for a job that
has the label `factory:stopped`. But a worker that runs already does not
read that label. It continues, pushes its branch and writes its end record.

What to build: the session asks the factory's code before it pushes. One
command reads the job ticket fresh, and says if the job is stopped or if
the start record of the session has an end record. The fixed prompt
(`src/routines/cloud-worker.prompt.md`) tells the session to run it before
each push and before the end record, and to stop when the answer is not
"go on". A read that fails is Not known, and the session does not push.

## What it must prove

- Pester tests of the pure decision: a stopped job, a start record with
  its end record, a closed job ticket and a failed read each say "do not
  push"; an open job with a running start record says "go on".
- A mutation check for each of those rules.
- A test of the prompt: it names the command before the push step.
- One sandbox run in `factory-sandbox`: the owner stops a job while its
  cloud worker runs, and the job branch gets no push after the stop.
