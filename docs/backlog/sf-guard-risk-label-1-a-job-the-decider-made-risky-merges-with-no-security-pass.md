# SF-GUARD-RISK-LABEL-1: a job that only the decider made risky can merge with no security pass

**OPEN.** Filed 2026-12-15 by SF-ROUTE-BUILDER-HOST-1 (from SF-RISKY-PC-ONLY-1). Kind: code.

> **Open board** | Open work | 121 | **SF-GUARD-RISK-LABEL-1** | **A job that the decider made risky, with no risky path changed, can merge with a review only: the guard asks for the security pass only on a risky path** |

## What is wrong

Design section 4 (The job facts) says that any `risk:` label makes a job
risky, and that a risky job gets the security pass. The owner's decision of
2026-12-15 (SF-ROUTE-BUILDER-HOST-1) says that a risky job still gets the
security pass, and that the guard still checks it.

The guard asks for the security pass only when a changed path is on a risky
path (`Get-SfGuardDecision`, check 3; SF-RISKY-PC-ONLY-1 measured this in the
code). A job that only the decider raised to risky (the label `risk:risky`)
changes no risky path. So the guard merges it with a review only.

Since 2026-12-15 such a job can go to a builder in Anthropic's cloud as well
as on the PC, so the gap now covers more jobs.

## What it must prove

- The design first: section 5 (Merging) says whether the guard reads the
  `risk:` labels of the job ticket, through the merge proof, and asks for the
  security pass when one is there. The merge proof schema changes with a
  version bump if it needs a new field.
- A Pester test: a job with `risk:risky` and no changed risky path is
  refused without a CLEAN security pass on the head commit, and allowed with
  one.
- A test that a label the guard cannot read is Not known, never "not risky".
- A mutation check of the new refusal (CLAUDE.md hard rule 12).
