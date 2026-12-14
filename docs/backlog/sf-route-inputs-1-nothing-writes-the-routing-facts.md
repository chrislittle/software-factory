# SF-ROUTE-INPUTS-1: nothing writes the job fact labels or the Paths and Needs lines, so each new job waits for the owner at routing

**DONE 2026-12-14.** PR: feat/sf-route-inputs-1-intake-facts. Filed 2026-11-29 by SF-ROUTE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTE-INPUTS-1** | 2026-12-14. **The coordinator writes the scope, complexity and risk labels at To sort, from the risk rules and the decider's answers.** |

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

## Done (2026-12-14)

**The decision.** The coordinator is the one writer of the job fact labels,
at To sort, for each job ticket, a child item of a feature too. Design
section 4 has a new block, The intake step, and section 6 names the
decider's answer document. The writer of the item file writes the Paths
and Needs lines (the owner, the agent that files the item, or the planner
for a child item). The bootstrap's backlog README and the user guide
already show both lines. The coordinator never writes the item file.

**What changed.**

- A new schema, `job-facts-answer` v1, with a sample and an entry in
  `docs/schema-changes.md`: the decider's answers for one job ticket and
  item. The scope is one-job, feature or not-sure; the complexity is
  simple, complex or not-sure; the risk is normal, risky or not-sure; each
  with a one-line reason.
- `Private/steps/JobFacts.ps1`: `ConvertFrom-SfJobFactsAnswer` reads the
  document. No answer, text that is not JSON, a document that the schema
  refuses, another schema version (by its number), or a document for
  another job ticket or item is "not sure" for each fact.
  `Get-SfJobFactsWrite` gives the labels to add, the owner flag and the
  reason. It writes only a fact with no label. It reads the decider only
  for a missing scope or complexity. A feature gets only its scope label.
  The risk rules come first (`Get-SfItemPathsRisk`, the rule that routing
  uses, now one function for both), and the decider can only raise the
  risk. Rules that cannot be read are Not known unless the decider says
  risky. Two labels of one kind are Not known, with the words of routing.
- The step table at To sort (`Get-SfFactsStep`): a write-facts step adds
  the labels, then writes the status, and the job stays at To sort. When
  the owner is needed, the labels go in the same label call as
  `factory:needs-owner`, after it. When every fact is on the job ticket,
  the job waits; a status comment that still shows the owner wait is
  written again without it. A facts document that is missing or that the
  step table cannot read is Not known.
- The coordinator reads, at To sort, the item file from the default
  branch, main's settings and the decider's answer
  (`Get-SfJobFactsAnswerText`, which gives none until SF-DECIDER-1). A
  failed read of the item file or of the answer is a failed read.
- `docs/architecture.md`, and a section "Added 2026-12-14" in SF-DECIDER-1
  that says what the decider must give.

**Not done here, and why.** The coordinator does not track the job fact
labels that it set, as it tracks a work type label (`Labeled`). A label
that GitHub lists late makes the next read add the same labels again,
which changes nothing on GitHub.

**Tests.** `tests/unit/JobFacts.Tests.ps1` (new, 51): the schema's fixed
sets are the reader's sets; each form of not sure; each writer rule; each
written label fed to `Get-SfJobRouteFacts`, which reads it with its case;
a risky job by the rules gets `risk:risky` when the decider says normal;
324 combinations with never two labels of one kind. `StepTable.Tests.ps1`:
a Describe for To sort (each step, each unreadable document, the owner
flag already set) and a kill-resume life with the real writer, with an
answer and with none. `Coordinator.Tests.ps1`: a Describe for To sort
(one label call, the risky path, a second run writes nothing, failed
reads, no answer, the owner's labels) and a kill-resume at each of the 4
writes. Changed on purpose: the To sort cases of `StepTable.Tests.ps1` and
`DoneMeans.Tests.ps1` give a facts document, because To sort now needs one.

**Mutation checks.** 33 applied, 33 caught, each restored in a `finally`,
with `git status` clean after it. 22 in `JobFacts.ps1` and the shared
risk rule: the no-answer check, the version check, the schema check, the
issue binding and the item binding, a scope or complexity label written
over, a feature with complexity and risk, the rules first, the decider's
raise, unread rules read as normal, the decider not sure of the risk, a
risk label on the job ticket ignored, two scope or two complexity labels,
the case of each label, the owner wait, an answer outside each fixed set,
the decider read with every label set, and a Paths entry never risky. 7 in
the step table: the facts in the owner's label call, a label outside the
set, two of a kind, the stale owner status, the write without the owner,
missing facts read as complete, and an unreadable status at To sort. 4 in
the coordinator: nothing read at To sort, an answer read error, an item
read error, and no facts for the step table. Two survived the first run,
and each got a test: the case of a complexity label (M17), and an
unreadable status comment or labels at To sort (M29).

**Full suite.** `./tools/Invoke-SfTests.ps1` on 2026-12-14, with main
(85863f5) in the branch: the analyzer clean, 4648 Pester tests passed, 0
failed, 1 skipped, and 9 node test files passed.

**Filed.** SF-INTAKE-HOURLY-1: the hourly run does not step a job at To
sort (design section 5 was owned by another open branch).
SF-ROUTE-INPUTS-SANDBOX-1: the sandbox run of "What it must prove", which
needs the decider and the move to Ready (SF-DECIDER-1).
**Not closed here.** SF-ROUTE-RISK-LABEL-1: a job whose item names a risky
path now gets `risk:risky` at intake, but a job whose branch changes a
risky path that its item did not name still gets no label.

### Review round 1 (2026-12-14)

The independent review said FIX FIRST.

- **MUST FIX: the status said a risky job needs no security pass.** The
  intake step built the status from the labels before its own label call.
  When the call added `risk:risky`, the status comment written in the same
  step said `security.needed = false`, and no later run at To sort wrote it
  again. Fixed: `Get-SfFactsStep` builds the status from a copy of the
  context with `securityNeeded` set when it adds `risk:risky`, as the route
  step does with the work type. This is done on the write-facts path and on
  the owner-wait path. The scope and complexity labels feed no field of the
  status. Tests: one step-table test for each path, and the coordinator's
  risky-Paths test and no-answer test now read `security.needed` from the
  written status. Mutation checks: 4 applied, 4 caught (each path built
  from the old context, the flag never set, the flag set for any label).
- **NOTE: a stop after the label call loses why the job waits.** When the
  decider is not sure only of the risk and the Paths rules say normal, a
  stop before the status write leaves "The job waits for the owner." with no
  reason. The owner flag stays, so the job does not move. Filed as
  SF-INTAKE-OWNER-REASON-1, not fixed here: the fix is a design choice in
  section 4, of the same family as SF-OWNER-WAIT-REASON-1.
- **Full suite after the fixes.** `./tools/Invoke-SfTests.ps1` on
  2026-12-14, with main (85863f5) in the branch: the analyzer clean, 4650
  Pester tests passed, 0 failed, 1 skipped, and 9 node test files passed.
