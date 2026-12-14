# SF-ROUTE-INPUTS-SANDBOX-1: no run in factory-sandbox has routed a new job whose job facts the coordinator wrote

**OPEN.** Filed 2026-12-14 by SF-ROUTE-INPUTS-1. Kind: probe.

> **Open board** | Stage 2: flows | 52 | **SF-ROUTE-INPUTS-SANDBOX-1** | **No sandbox run yet: a new job routed with job facts that the coordinator wrote, and no person's label** |

## What it is

SF-ROUTE-INPUTS-1 built the intake step: at To sort the coordinator writes
the job fact labels from the risk rules and the decider's answers (design
section 4, The intake step). Tests prove it with a model of GitHub only.
Its "What it must prove" also asked for a run in `factory-sandbox`. That
run needs two parts that are not built:

- the decider and the reader of its answer (SF-DECIDER-1). Without an
  answer, each new job waits for the owner at intake;
- the move from To sort to Ready, by the decider's intake answer
  (SF-DECIDER-1).

## What it must prove

- In `factory-sandbox`: a new job ticket at To sort, whose item file has a
  Paths line and a Needs line, gets its scope, complexity and risk labels
  from the coordinator, with the decider's answer.
- The job then moves to Ready and is routed to a work type. No person
  writes a label at any point.
- A second job whose Paths line names a risky path gets `risk:risky`, though
  the decider says normal.
- The result, with the issue numbers and the date, is written here.
