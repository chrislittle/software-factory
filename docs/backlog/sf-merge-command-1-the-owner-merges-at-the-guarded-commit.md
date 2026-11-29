# SF-MERGE-COMMAND-1: the owner can merge a job from a PC, and the command runs the guard and merges at the commit it allowed

**OPEN.** Filed 2026-11-29 by SF-ROUTINE-PROBES-1. Kind: code.

> **Open board** | Stage 1: pieces | 27 | **SF-MERGE-COMMAND-1** | **The owner has no merge command that runs the guard first** |

## What it is

Design section 5, "Who makes the merge call", way 3. A routine's auto mode
safety check refused the merge call, so one way is that the owner merges.
GitHub's merge button names no commit, so it cannot carry the guard's commit
id. A tool, `tools/Merge-SfJob.ps1 -Repository <owner>/<name> -Job <issue>`,
reads the job fresh from GitHub, runs the guard (SF-GUARD-1) on the pull
request's head, and only on an allow makes the merge call with that commit id
through the boundary folder. On a refusal it prints each reason and merges
nothing.

## What it must prove

- Pester tests with the boundary mocked: an allow merges with exactly the
  commit id the guard allowed; each refusal merges nothing and prints the
  reason; a head that moved after the check gets GitHub's refusal and the tool
  says so.
- In `factory-sandbox`: one job merged with the tool, and one refused because
  a commit was pushed after the check.
- No interactive prompt (CLAUDE.md hard rule 6): the owner's run of the tool
  is the decision.