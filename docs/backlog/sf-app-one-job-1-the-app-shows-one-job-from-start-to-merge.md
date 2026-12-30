# SF-APP-ONE-JOB-1: the app shows one job from its start to its merge, live, in one place

**OPEN.** Filed 2026-12-30 by SF-FIRST-RUN-SANDBOX-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 1 | **SF-APP-ONE-JOB-1** | **TOP PRIORITY (owner, 2026-12-30): the owner cannot follow a job in one place; it is spread over GitHub and the Claude scheduled tasks** |

## What is wrong

In the first real job, the owner followed the work in GitHub's issues, pull
requests and Actions pages, and in the history of the Claude scheduled tasks.
The owner said that it was not possible to follow what happened in a clean way,
and that the app must be a top priority.

The control panel (`Start-SfApp`) was not used in that job, so what it shows of
such a job is not measured yet.

## What to do first

Open the control panel on the public sandbox and compare it with job ticket 11.
Write down each question below that it does not answer. Then change the design,
show the owner a picture of the screen, and build.

The questions of the owner in that job, which one screen must answer:

- Where is the job now, and what happens next?
- Which worker runs now, since when, and where can I open its session?
- Is an extra session real work or not?
- What did the review find, and what did the builder change?
- Did the tests pass, and on which commit?
- Does something wait for me, and what do I press?

## Related items

Read them before the build, and take from each only what this screen needs:
SF-READY-TO-MERGE-1, SF-APP-NOTIFY-1, SF-APP-PAUSE-STATE-1, SF-APP-LIVE-2,
SF-APP-ACTIONS-1, SF-APP-PICKER-READ-1. The form of the app (a page, or a
desktop program) stays the owner's decision in SF-DELIVERY-ROUTE-1.

## Not verified

If a program can read the state of a cloud session from Anthropic. The page of
cloud scheduled tasks names no such call (design section 7). The claim comment
on the job ticket shows today that a session took the work.

## What it must prove

- With the data of job ticket 11, one screen answers each question above, or
  says "Not known" and why. Node tests hold this with a fixture of that job.
- The screen changes with no reload when the job moves.
- A job that waits for the owner's merge is in Your actions, with the command.
- The next real job in the sandbox: the owner follows it from start to merge in
  the app only.
