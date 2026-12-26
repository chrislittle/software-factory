# SF-CLOUD-START-RETRY-1: a cloud worker start that a read wait refused gets no second try

**OPEN.** Filed 2026-12-25 by SF-READ-WAIT-TIME-1. Kind: code.

> **Open board** | Open work | 92 | **SF-CLOUD-START-RETRY-1** | **A worker start that waited in a queue for 2 hours can be refused, and then nothing starts that worker again** |

## What it is

The coordinator writes a start record on the job ticket. The event of that
comment starts the run that starts a worker in Anthropic's cloud. That run
reads the job ticket first. If the status comment has the read wait mark, it
answers Not known and starts nothing (design section 14.1). No new event comes
for the same start record, so the worker does not start later.

This needs an event run that waited for 2 hours or more: the mark comes only
2 hours after the first failed read. The Copilot cloud agent start has the
same shape. The job then stays at its state with a start record and no worker
until the rules for a worker with no end record act.

The PC start does not have this gap: the command looks at each job again in
its next run.

## What it must prove

- A test: a start that a read wait refused starts one time after the reads
  work, and never two times.
- The same test for the Copilot cloud agent.
- A kill-resume test between the claim and the start.
- A mutation check of the rule.
