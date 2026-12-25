# SF-PC-RUN-COUNT-1: the PC run counts a worker that is Not known apart

**OPEN.** Filed 2026-12-24 by SF-APP-WORDS-1. Kind: code.

> **Open board** | Open work | 150 | **SF-PC-RUN-COUNT-1** | **The PC run report has one count for the workers that run and the workers whose state is Not known** |

## What it is

`Invoke-SfPcWorkerRun` adds to its count Running when a worker runs, and also
when it could not read the state of the worker or could not write its end record.
So the first line of the report says "2 run or are Not known". The owner cannot
tell from that line how many run. Unknown is its own answer (CLAUDE.md hard
rule 13), so it needs its own count.

## What it must prove

- The report has one count for the workers that run, and one for the workers
  that are Not known.
- A test for each place that adds to the count now: a new claim, the time limit
  of the run, a status script with no answer, an answer outside the known ones,
  a stop script that did not stop the worker, an end record that the command
  could not write, and a worker that runs already.
- Each reader of the counts still gets a correct number.
- Each new rule has a mutation check.
