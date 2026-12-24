# SF-PC-OWN-END-DENIALS-1: when a PC builder posts its own end record, no report names the commands that Claude Code denied it

**DONE 2026-12-24.** PR: fix/sf-pc-own-end-denials-1-denied-calls-are-reported. Filed 2026-12-10 by SF-PC-WORKER-SANDBOX-1 (the fourth run). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-OWN-END-DENIALS-1** | 2026-12-24. **The PC run names the commands that Claude Code denied an ended builder, one time, also when the builder posted its own end record** |

## What is wrong

Measured in the fourth sandbox run (2026-12-10, job ticket 48). The builder
ran after the scheduled task's run had ended. Claude Code denied two of its
commands, and the builder posted its own end record `result failed`. The
next run of the PC command reported "0 started, 0 running, 0 ended, 0
stopped". It did not read the worker again, so its report did not name the
two denials. The maintainer found them only by reading `worker.log` by
hand.

SF-PC-BUILDER-GH-DENIED-1 built the denial report for a worker that the PC
command reads as ended. A builder that posts its own end record ends that
path, so a denied command shows nowhere. Which code path drops the worker
is not traced yet.

## What it must prove

- A test with the boundary mocked: a worker folder whose builder posted its
  own end record, with a `worker.log` that holds a denial. The next PC run
  names the denied tool and command in the report line, one time only.
- The denied command never goes to GitHub (the rule of
  SF-PC-BUILDER-GH-DENIED-1).
- A mutation check for each rule.
