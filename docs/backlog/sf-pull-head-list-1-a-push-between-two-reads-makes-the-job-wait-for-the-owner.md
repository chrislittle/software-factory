# SF-PULL-HEAD-LIST-1: a push between the read of the branch and the read of the pull request list makes the job wait for the owner

**OPEN.** Filed 2026-12-24 by SF-GUARD-STALE-LOOP-1 (review round 1). Kind: code.

> **Open board** | Stage 1: pieces | 117 | **SF-PULL-HEAD-LIST-1** | **A push between two reads of one coordinator run makes the job wait for the owner at once** |

## What it is

Design section 5, A stale head that stays. The job read takes the head commit
from the branch `factory/job-<n>`. Then it reads the list of the branch's pull
requests. At CI, the step table compares the two (`Get-SfNextStep.ps1`). If
they differ, the job waits for the owner at once. The reason is "Not known:
the pull request head and the branch head are not the same commit."

A push between the two reads gives the two commits, and nothing is wrong. The
next run would read the new head in both places. But the job has
`factory:needs-owner` already, so the owner must remove it. The review of
SF-GUARD-STALE-LOOP-1 showed this in a test with a push between the two reads
(`-Lock none`). The rule was on `main` before that item.

That item gave the later read, the head in the guard's decision, a count and a
time. The read of the list has none. It is not measured how often such a push
comes between the two reads, or if GitHub gives a late head in the list.

## What it must prove

- A coordinator test for each lock choice: a push between the read of the
  branch and the read of the list is no wait for the owner. The run writes no
  label, no reason and no count, and the next run steps the job.
- A coordinator test: a list that stays late, with a branch that does not
  move, follows the rule of the stale head that stays. The job waits for the
  owner only after 2 hours and 3 runs, with a reason that names the two
  commits.
- No guard question and no merge comes from a run where the two heads differ.
- A kill-resume test at each write, and a mutation for each rule.
