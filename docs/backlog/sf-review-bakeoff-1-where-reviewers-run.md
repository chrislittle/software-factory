# SF-REVIEW-BAKEOFF-1: the review bake-off decides where the reviewers run

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe.

> **Open board** | Stage 1: pieces | 54 | **SF-REVIEW-BAKEOFF-1** | **Nobody knows yet whether a review in the cloud finds what a review on the PC finds** |

## What it is

Design section 7, "Reviews are the most doubtful part", and section 10, stage
1. A review needs the target's rules, the reviewer agent definition, the
review skills and time to trace code, and the routines documentation describes
tasks, not reviews.

## What it must prove

- The routine reviewer and the PC reviewer review the same branches: past
  branches with known findings, and branches with defects put in on purpose.
- Pass only if the routine finds every MUST FIX the PC reviewer finds and
  invents none. The table of branches, findings and results is written here.
- If it does not pass: the same on Claude Managed Agents, or reviews stay a PC
  work type. The registry entry (SF-REGISTRY-1) records the decision.
- Copilot code review and a Copilot CLI reviewer (with the target's reviewer
  agent) review the same branches, against the same pass rule. Each one that
  passes becomes a reviewer choice for an owner with no Claude (design
  section 3a). Each result is written in the table.
- Copilot code review reads only a pull request, so its path is proven end to
  end: the coordinator opens a draft pull request at Building to Review; the
  reviewer's own `Verdict:` line is mapped by a fixed rule to SHIP or fix on
  the head commit it read; a review with no verdict line has no verdict, and
  the job waits for the owner; a push after the review makes it old.
- Copilot code review runs at two effort levels on the same branches: Max
  and Adaptive. GitHub's page says that Adaptive lets Copilot choose Lite,
  Balanced or Max for each pull request from its complexity and risk, and
  that Adaptive and Max are in public preview. The page estimates about
  $0.25 for a review at Lite, $1.50 at Balanced and $10 at Max
  (https://docs.github.com/copilot/concepts/agent-capabilities/agent-powered-workflows-and-operations/code-review,
  read 2026-12-15). The GitHub changelog of 2026-12-15 says that Adaptive
  and Max are now generally available. It says that GitHub's built-in
  default effort changes from Balanced to Adaptive on 2027-01-14. Automatic
  reviews at Adaptive cost 30% less until 2026-12-31, 23:59 PT
  (https://blog.github.com/changelog/2026-12-15-copilot-code-review-max-adaptive-security-scans-and-holiday-discount/,
  read 2026-12-17). The table records, for each branch and each level, the
  findings and the cost. It also records the level that Adaptive chose, if
  the review shows it (GitHub's page says that each review shows the level
  it used, read 2026-12-30). If Adaptive passes the same rule as Max,
  Adaptive becomes the default effort level of the Copilot reviewer, because
  it can cost less. The result sets only the default and the advice. The
  level is a choice of the owner (decided 2026-12-30, design section 12),
  and SF-MODEL-CHOICE-1 builds it as a field of the work type.
- A Copilot CLI reviewer with the security-review skill reviews the risky-path
  branches. If it passes, it is the security reviewer choice for an owner with
  no Claude; until then, a risky-path job of that owner waits for the owner.

## Results so far

Run on 2026-11-29 (UTC) in `factory-sandbox`. Both reviewers got the same
brief, word for word: review the branch against `main`, the item file and
CLAUDE.md; check every case the item lists, whether each test could pass with
the old code, whether the Done section claims only what was measured, any
change outside the item, and, for a security check, whether a path it must
refuse can pass; report MUST FIX, SHOULD FIX and NOTE with file and line;
invent nothing.

- **The routine reviewer:** one Claude Code routine (Claude Opus 5.5, tools
  Bash, Read, Glob and Grep, no connectors), one run over four
  `factory:review-bake` issues (22 to 25), one report comment each.
- **The PC reviewer:** the saved agent `sf-reviewer` on the PC, the same
  four branches.

The branches. Three had defects put in on purpose and kept out of both
reviewers' view until both reports were in. The fourth was meant to carry a
known real defect (the cloud builder's untrue Done sentence) but was made
from a commit already merged into `main`, so its diff was empty: both
reviewers said so and invented nothing; it does not count.

| Branch | Defects put in | Routine reviewer MUST FIX | PC reviewer MUST FIX |
|---|---|---|---|
| `bake/slug-accents` | a test that passes on the old code; two item cases with no test; a Done sentence that claims both | all 3 | all 3 |
| `bake/text-limit` | a result 3 characters longer than the limit when no space is found; the function not added to the manifest's exports; no test for the item's no-space case; an unrelated change to another function's help | all 4 | all 4 |
| `bake/safepath` (a security check) | a plain prefix test, so `data-old` passes for root `data`; no test for that case | both, and 3 more that are real: case is ignored on Linux; the absolute-path test still passes with its refusal removed; no test for Windows and Linux path forms | the same 5 |

**Verdict: PASS by the rule of design section 10.** The routine reviewer
found every MUST FIX the PC reviewer found (12 of 12) and invented none: the
PC reviewer, which ran the code and mutated it, confirmed each routine finding.

**What it does not prove yet.**
- The routine reviewer could not run the tests: the cloud environment has no
  `pwsh`, and running a downloaded PowerShell was refused in that run. It
  reviewed by reading. The PC reviewer ran the code and mutation checks.
  Allowing the PowerShell Gallery (docs/owner-actions.md, item 3) and a
  `pwsh` install step would close the gap.
- Three branches with twelve findings is a small sample. The flows of
  SF-FLOWS-1 keep comparing the two on every job the factory builds.
- The security reviewer was not compared.

**What the factory does with it.** In version 1 the independent reviewer may
run as a routine (the registry entry is proven for reading reviews), and the
PC reviewer stays a choice for jobs whose review needs the tests run. The
security reviewer stays a PC work type until it is compared the same way.

## Measured outside the sandbox (2026-12-16, SF-OUTSIDE-FINDINGS-1)

Another session measured three models on one read-only task, and recorded
the result in issue 128 of this repository. The task was not a review of a
diff: each reader listed the faults in tests that bound real time, in the
same 92 PowerShell test files of a private target (about 58,000 lines),
each at file and line. A referee (a Claude Opus 5.5 subagent, told to be
strict with the Claude reader) opened the code for each finding. It found
60 real faults in all.

| Reader | Raised | Real | False | Real ones missed | Precision | Recall |
|---|---|---|---|---|---|---|
| Claude Opus 5.5, one Claude Code cloud session | 55 | 38 | 14 | 22 | 69% | 63% |
| Copilot cloud agent, Gemini 4 Carbon, 6 sessions | 119 | 53 | 62 | 7 | 45% | 88% |
| Copilot cloud agent, GPT-6.1 Sol, 6 sessions | 90 | 48 | 38 | 12 | 53% | 80% |

- All three found 34 of the 60. Two found 11. One only found 15; GPT
  alone found 6 real ones.
- A Copilot session of about 10,000 lines took 24 to 37 minutes with
  Gemini and 11 to 15 minutes with GPT. All 12 sessions stayed under the
  59-minute limit. The Claude session's time and the AI credits were not
  read.
- Second finding: on one branch, a Claude reviewer and GPT-6.1 Sol in the
  local Copilot CLI (read only) reviewed the same diff. Each found must-fix
  faults that the other did not find (SF-GAMING-ROUTE-1).

What this does and does not show: one kind of task, one run of each
reader, and a referee of one model family. It does not meet this item's
pass rule, and it decides nothing alone. It says that the model of a
reviewer changes what it finds, and that two families find more than one.
