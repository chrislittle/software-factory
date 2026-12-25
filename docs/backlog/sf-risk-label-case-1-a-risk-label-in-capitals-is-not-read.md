# SF-RISK-LABEL-CASE-1: a risk label in capitals is not read, so a risky job can lose its security pass

**DONE 2026-12-24.** PR: fix/sf-risk-label-case-1-the-risk-label-ignores-case. Filed 2026-12-05 by SF-JOB-FACTS-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RISK-LABEL-CASE-1** | 2026-12-24. **A risk label makes a job risky in any case, such as Risk:risky: the job gets its security pass.** |

## What is wrong

SF-JOB-FACTS-1 made routing find a `scope:` or `complexity:` label with its
name in any case, so a label in capitals is never missed (design section 4,
The job facts). A `risk:` label still compares with its case in three
places:

- routing: `Get-SfJobRouteFacts`
  (`src/SoftwareFactory/Private/registry/JobRouting.ps1`), `-clike 'risk:*'`;
- the step table: `securityNeeded` in `Get-SfNextStep`
  (`src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1`), `-clike 'risk:*'`;
- the app: the risky flag of each job (`src/app/index.html`,
  `startsWith('risk:')`).

A person who writes `Risk:risky` by hand, or a writer that gets the case
wrong, makes a label that no reader sees. The risk rules still read the
Paths line in routing, so a job on a risky path still goes to the PC. But a
job that only the decider raised to risky goes to a cloud builder, and the
step table starts no security reviewer for it. The label is there, so the
owner sees "risky" on GitHub and the factory does not act on it.

The writer of SF-ROUTE-INPUTS-1 will write `risk:risky` with its case, so
this matters for a label from a person, or for a writer with a defect.

## What it must prove

- The design first: section 4 says how a `risk:` label name compares. The
  safe answer is with no case, because a label can only raise the risk.
- Routing, the step table and the app each read a `risk:` label in any case
  as risky. A Pester test for routing and for the step table, and a node
  test for the app, each with `Risk:risky` and `RISK:src`.
- The three readers agree: one fixture in `tests/fixtures/` holds the
  label cases, and the Pester and node tests both read it (AGENTS.md
  section 1, point 7).
- A mutation check for each reader: back to a compare with case, and its
  test fails.

## Done (2026-12-24)

**What changed.** One rule says which label is a risk label:
`Test-SfRiskLabel` (`Private/registry/RiskLabel.ps1`), and `isRiskLabel` in
the app. A name that starts with `risk:`, in any case, is one. Design
section 4 says so. `tests/fixtures/risk-labels.json` holds the two to one
list of 18 names, 11 of which are no risk label.

**Each reader.**

| Place | Decision |
|---|---|
| Routing, `Get-SfJobRouteFacts` | reads any case now |
| The check of the work type label, `Get-SfWorkTypeLabelAnswer` (new in SF-ROUTE-PIN-1) | reads any case now |
| Step table, `securityNeeded` in `Get-SfNextStep` | reads any case now |
| Branch risk step, `Test-SfBranchRiskNeed` | reads any case now; before, it wrote a second label |
| Intake step, `Get-SfJobFactsWrite` | reads any case now; before, it wrote a second label |
| Coordinator, the check that GitHub lists the label that this run set (`Read-SfCoordinatorJob`) | the risk label counts in any case; the work type label keeps its case |
| App, `jobView` | reads any case now |
| Step table, `Get-SfFactsStep` and `write-risk`; coordinator, the note of a label that the run set and the words for a missing label | no change: they read the exact name that the factory's own code wrote |
| Bootstrap, the label that it makes | no change: it writes the exact name, and already ignores case when it looks for it |
| Guard, merge proof, merge command | no change: none reads a risk label (SF-GUARD-RISK-LABEL-1) |

**Add and remove.** No part removes a risk label. The coordinator adds
`risk:risky` only when no risk label in any case is there. Whether GitHub
reads two spellings as one label is not verified. The change is right with
both answers.

**Found on the way.** `-ilike` follows the language settings: with `tr-TR`
it does not find `RISK:`. So the rule compares character codes.

**Tests.** Pester: BranchRisk, JobFacts, StepTable and Coordinator. Node:
app-job-facts. Two old tests said that a label in capitals is no risk label;
they now say the new rule. A gate in BranchRisk reads
the strings of each PowerShell file of `src/` and `tools/`. Only
`Test-SfRiskLabel` may hold a string with `risk:` and no space after it. Only
the files that write the label may hold `risk:risky`. A node test does the
same for the page and `src/app/external/`. The gate found the
`-clike 'risk:*'` that SF-ROUTE-PIN-1 brought in `WorkTypeLabelCheck.ps1`.

**What the gate does not find.** The review showed these limits:

- a pattern where `risk` and the colon are apart, such as
  `^(?:risk|scope):`;
- a name that the code splits at the colon, such as
  `.Split(':')[0] -ceq 'risk'`;
- a compare with the exact `risk:risky` in one of the five writer files.

**Mutation checks.** 22 applied, 22 caught. The rule: a compare with case; `-ilike`;
no colon; the name anywhere in the text; no check that the entry is text.
Each reader back to the old compare: routing, the step table, the branch risk
step, the intake step. The check of the label that this run set: the exact
name only; any label counts; the work type label in any case. The app: a
compare with case; the name anywhere in the text; `toLowerCase` (it reads the
Kelvin sign as k); `jobView` back to the old compare. The Coordinator ones ran
on a copy of its test file that holds only the 4 `It` blocks of this check. The gate: `risk:risky`
allowed in each file; a sentence counts as a compare; no pass for the rule's
own file. The page: a second compare beside `isRiskLabel`.
After the review: the check of the work type label back to the old compare,
and the gate back to a string that starts with `risk:`.

**Full suite.** The first run had one failure: the merge call gate refused
`[string]::Equals` in `Read-SfCoordinatorJob`. The code now uses `-contains`,
and the gate did not change. The second run, on commit 7be8e1ad: 8038 passed, 0
failed. After later merges of main, only the touched test files ran, until
2026-12-25. The full suite then ran again, with SF-INTAKE-READY-1 and the change
below: 8944 passed, 0 failed.

**After SF-INTAKE-READY-1.** That item added a reader on main that compared the
name with its case: `Get-SfRiskAcceptedState`, which reads whether the owner
accepted a normal risk. The gate of this item found it. It now calls
`Test-SfRiskLabel`, with a test for each spelling. One more mutation: that
reader back to the old compare, caught.

**Filed.** SF-LABEL-CASE-PROBE-1 (how GitHub compares label names, and the
other labels) and SF-CULTURE-COMPARE-1 (a risky path in capitals with the
Turkish language settings).
