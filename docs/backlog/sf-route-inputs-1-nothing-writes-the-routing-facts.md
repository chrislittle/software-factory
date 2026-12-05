# SF-ROUTE-INPUTS-1: nothing writes the job fact labels or the Paths and Needs lines, so each new job waits for the owner at routing

**OPEN.** Filed 2026-11-29 by SF-ROUTE-1. Kind: code.

> **Open board** | Stage 1: pieces | 18 | **SF-ROUTE-INPUTS-1** | **Each new job waits for the owner at routing until a person writes its scope and complexity labels and its Paths and Needs lines** |

## What is wrong

SF-ROUTE-1 routes a job at Ready from three facts: the `size:` label of the
job ticket, and the `> **Paths** |` and `> **Needs** |` lines of its item file
(design sections 4 and 7). A missing fact is Not known, and the job waits for
the owner with the reason.

No part of the factory writes these facts yet. The decider's intake answers
(design section 6) do not include them, and the item files of the sandbox
targets have neither line. Read 2026-11-29 in `factory-sandbox`: job 41 has no
size label, and its item file names its one file in a plain sentence. With
SF-ROUTE-1, job 41 would wait for the owner with "Not known: the job ticket
has no size label."

## What it must prove

- A design decision first: which part writes the size label and the two
  lines (the decider at intake, the planner for a child item, or the owner in
  the app), and how the owner sees and changes them.
- A test for each writer: the facts it writes are the ones routing reads.
- In `factory-sandbox`: a new job ticket at Ready with its facts written by
  that part is routed with no person's label.
- Changed 2026-11-30: SF-JOB-FACTS-1 replaces the size label with scope,
  risk and complexity. This item writes those labels, not a size.
- Changed 2026-12-05 (SF-JOB-FACTS-1 is done): the design decision of the
  first point is made. The coordinator is the one writer of the job fact
  labels, at intake, for each job ticket, a child item of a feature too
  (design section 4, The job facts). It writes `scope:one-job` or
  `scope:feature`, `complexity:simple` or `complexity:complex`, and
  `risk:risky` when the risk rules or the decider say risky. It applies the
  risk rules first (a Paths entry on a risky path of the settings file or
  of the floor), and the decider can only raise the risk. The decider
  writes only its answers and its reasons. If the decider is not sure, the
  coordinator writes no label, and the job waits for the owner.
- A test for each label: the coordinator writes the label that routing
  (`Get-SfJobRouteFacts`) reads, with its case, and never two labels of one
  kind. A test that a risky job by the rules gets `risk:risky` when the
  decider says normal.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

Design section 4b: the decider also writes the priority label at intake
(SF-PRIORITY-DECIDER-1). That write is not part of this item. This item's
design decision, which part writes the job facts, must give the same answer
for a child item of a feature, because each child item gets its own
difficulty (design section 7, The difficulty of a job).
