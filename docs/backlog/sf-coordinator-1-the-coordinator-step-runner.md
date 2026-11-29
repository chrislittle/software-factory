# SF-COORDINATOR-1: the coordinator reads a job from GitHub, runs the step table and does its actions

**OPEN.** Filed 2026-11-28 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Stage 1: pieces | 14 | **SF-COORDINATOR-1** | **The step table decides each step, but no code yet reads a job from GitHub or does the step** |

## What it is

SF-STEP-TABLE-1 built `Get-SfNextStep`, a pure function. Nothing yet calls it.
This item builds the coordinator's step runner, with every GitHub call in
`src/SoftwareFactory/Private/external/` (CLAUDE.md hard rule 2):

- Read the job's state as the document that `Get-SfNextStep` takes: the
  labels, the factory's own status comment, the branch head, the pull
  request (with "main merged in"), every `CI result` run on the branch (all
  pages), the review verdicts, the workers from each work type's status
  script, the free builders, the lock, and what could not be read
  (`readErrors`).
- Find the ONE status comment: the factory's own, by its author and its
  marker. A comment by anyone else that holds the marker is not the status
  comment. Edit it in place; make it only when the job has none.
- Do the actions in their order: labels, worker start, pull request, the
  guard (`ask-guard`, then run the step again with the guard's answer), the
  merge call with its commit id, and the status write.
- Hold the lock between two coordinator runs (design section 5, "The lock",
  measured in SF-ROUTINE-PROBES-1) for the whole step, and release it after.
- Claude Code adds a footer to every comment a routine posts. The status
  reader already reads only the block; the lock reader reads only the first
  line.

## What it must prove

- Pester tests with the boundary functions mocked: each action calls the
  right boundary function, in order, and the merge call carries the commit
  id from the step table.
- A status comment by another account that holds the marker is not read as
  the status comment.
- A paged list (CI runs, comments) is read to its last page, or the read is
  a `readErrors` entry.
- A kill-resume test of the real runner against a mocked GitHub (hard rule
  3), the same as `tests/unit/StepTable.Tests.ps1` does for the model.
- A sandbox run in `factory-sandbox` moves one job from Ready to Merged.
