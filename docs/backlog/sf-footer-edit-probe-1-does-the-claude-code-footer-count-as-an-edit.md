# SF-FOOTER-EDIT-PROBE-1: probe whether the footer Claude Code adds to a comment makes the comment read as edited

**OPEN.** Filed 2026-11-29 by SF-STEP-INPUT-1 (review note 4). Kind: probe.

> **Open board** | Stage 1: pieces | 100 | **SF-FOOTER-EDIT-PROBE-1** | **If the footer that Claude Code adds counts as an edit, every record from a cloud scheduled task reads as Not known** |

## What it is

Claude Code adds a footer to each comment it posts (design section 5,
measured in the routine probes). The merge proof reads a verdict record as
Not known when it was edited after it was made: `updated_at` is not
`created_at` (`Get-SfJobRecord`, SF-MERGE-PROOF-1). SF-STEP-INPUT-1 uses the
same rule for an end record (`Get-SfJobWorkers`) and reads verdicts through
the same reader.

Not measured: whether the footer goes in with the first post, or as an edit
after it. If it is an edit, every verdict record and every end record that a
cloud scheduled task (formerly routine) posts reads as edited. Then each such
job waits for the owner at Building or Review, and the guard refuses every
merge as Not known.

## What it must prove

- In `factory-sandbox`, a cloud scheduled task posts a record comment with
  the footer. The run reads `created_at` and `updated_at` from the REST
  interface and writes both here with the date.
- If they differ: a change to the edit rule in `docs/design.md` first (for
  the merge proof and the job reader together, one rule), with a Pester test
  on the measured comment shape and a mutation of the new rule.
- If they are the same: the measurement is written in design section 5 beside
  the edit rule.
