# SF-REVIEW-BAKEOFF-1: the review bake-off decides where the reviewers run

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe.

> **Open board** | Stage 1: pieces | 23 | **SF-REVIEW-BAKEOFF-1** | **Nobody knows yet whether a review in the cloud finds what a review on the PC finds** |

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
- A Copilot CLI reviewer with the security-review skill reviews the risky-path
  branches. If it passes, it is the security reviewer choice for an owner with
  no Claude; until then, a risky-path job of that owner waits for the owner.
