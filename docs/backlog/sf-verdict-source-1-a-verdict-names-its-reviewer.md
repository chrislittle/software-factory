# SF-VERDICT-SOURCE-1: the coordinator proves which reviewer wrote each verdict

**OPEN.** Filed 2026-11-29 by SF-STEP-TABLE-1. Kind: code and probe.

> **Open board** | Stage 1: pieces | 15 | **SF-VERDICT-SOURCE-1** | **Nothing yet proves that a SHIP comes from the factory's reviewer, so every verdict reads as Not known** |

## What it is

The step table reads a review verdict only when the verdict names its commit
and the boundary marked it `trusted = $true` (SF-STEP-TABLE-1). A verdict
that is not trusted is Not known, and the job waits for the owner.

Comments from a routine carry the owner's GitHub user (measured in
SF-ROUTINE-PROBES-1, 2026-11-29). So the comment's account alone does not show
which reviewer wrote a verdict, or that a reviewer wrote it at all. Anybody
with write access, or a model, can write "SHIP" in a comment.

This item decides and builds how the boundary marks a verdict trusted: for
example, the verdict ties to a worker start the coordinator recorded (kind,
round, commit), or the verdict is signed with a secret that only the
reviewer worker holds. The choice needs the security pass (AGENTS.md section
5). It may also change SF-GUARD-1, which reads the same verdicts.

## What it must prove

- A verdict comment written by hand on the job ticket, with the right words
  and the right commit, is not trusted.
- A verdict from the factory's reviewer for the head commit is trusted.
- A verdict for another commit is not counted (already in the step table).
- A sandbox run: a hand-written "SHIP" does not move a job.
