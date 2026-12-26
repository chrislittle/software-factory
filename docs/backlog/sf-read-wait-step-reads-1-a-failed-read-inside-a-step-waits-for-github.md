# SF-READ-WAIT-STEP-READS-1: a read that fails inside a step or the guard still makes the job wait for the owner

**OPEN.** Filed 2026-12-25 by SF-READ-WAIT-TIME-1. Kind: code.

> **Open board** | Open work | 60 | **SF-READ-WAIT-STEP-READS-1** | **One failed read inside a step makes the job wait for the owner at once, also when GitHub answers a minute later** |

## What it is

SF-READ-WAIT-TIME-1 covers the reads of the job: the reads before the step
table decides (design section 14.1). A step can also read GitHub itself, for
example before it asks for a test run or a merge run, and the guard reads the
merge proof. When such a read fails, the step fails or the proof is Not known.
The job then gets `factory:needs-owner`, and only an owner can remove it. So a
short GitHub fault at that moment is still hand work for the owner.

Not done in SF-READ-WAIT-TIME-1: it needs a rule that tells a read that
GitHub did not answer from a refusal of the guard and from a write that
GitHub did not confirm. The guard's refusals must stay as they are.

## What it must prove

- A list of each step that reads GitHub, with what happens when the read
  fails.
- A test for each: one failed read starts nothing, merges nothing and sets no
  label. The next run whose reads work goes on.
- A test: past the limit of section 14.1 the job has the read wait mark.
- A test: a refusal of the guard on facts that were read still waits for the
  owner. No refusal of the guard changes.
- A kill-resume test of each changed step, and a mutation check of each rule.
