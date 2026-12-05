# SF-DIFFICULTY-1: nothing says whether a job is easy or hard

**OPEN.** Filed 2026-12-04 by SF-QUEUE-AGENT-1. Kind: code. Waits for SF-JOB-FACTS-1, and for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 107 | **SF-DIFFICULTY-1** | **The owner cannot see whether a job is easy or hard, and routing cannot read it** |

## What is wrong

Design section 7, The difficulty of a job (added by SF-QUEUE-AGENT-1). The
owner asked on 2026-12-03 whether the factory knows which jobs are "easy vs
hard". The design now gives one word for each job, Easy or Hard, by a rule
from the three job facts of SF-JOB-FACTS-1: scope, risk and complexity. No
code makes that word, and the app does not show it.

This item does not make the job facts. SF-JOB-FACTS-1 names the labels and
their one writer, and SF-ROUTE-INPUTS-1 writes them. The decider's answer
for the complexity is a step of SF-DECIDER-1 (design section 6).

## What to build

- One pure function in the module that gives Easy, Hard or Not known from
  the labels of the job facts, by the table of design section 7.
- The same rule in the app, in JavaScript. Both read one fixture in
  `tests/fixtures/` (AGENTS.md section 1, point 7).
- The difficulty is never stored: no label, and no field of the status
  comment. So this item changes no schema. If the app snapshot must carry
  the three job facts, that schema change belongs to SF-JOB-FACTS-1.
- The app shows Easy, Hard or Not known on each job, with the three job
  facts and the decider's reason.

## What it must prove

- A Pester test and a node test for each row of the table, from the one
  fixture: easy; hard by risk alone; hard by complexity alone; hard by
  both; a feature, which has no difficulty.
- Each job fact that is missing, doubled or outside its fixed words gives
  Not known, one test for each fact. Not known is never Easy.
- A mutation check for each term of the rule, in each language, with only
  that language's tests run.
- The words on screen are "Easy", "Hard" and "Not known", never a label
  name (the owner-words skill).

## Changed 2026-12-05 (SF-JOB-FACTS-1 is done)

The labels are fixed (design section 4, The job facts): `scope:one-job` or
`scope:feature`, `complexity:simple` or `complexity:complex`, and
`risk:risky`. Any `risk:` label makes a job risky, and no label says
normal. Routing reads them in `Get-SfJobRouteFacts`
(`src/SoftwareFactory/Private/registry/JobRouting.ps1`): a scope or
complexity label name with no case, its value with its case. The rule of
this item reads the labels the same way, and its fixture holds a case for
each. The app snapshot already carries the labels of each job, so this
item needs no schema change for them.
