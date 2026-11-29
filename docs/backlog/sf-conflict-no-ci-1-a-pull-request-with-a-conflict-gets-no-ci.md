# SF-CONFLICT-NO-CI-1: a pull request with a merge conflict and no CI result does not wait in silence

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Open work | 75 | **SF-CONFLICT-NO-CI-1** | **A job whose pull request has a merge conflict gets no CI result and waits with no reason** |

## What it is

Design section 14.3. The review read that GitHub does not start a
`pull_request` workflow while the pull request has a merge conflict. The
review did not name the page, so this item cites it first, or measures it in
`factory-sandbox` (CLAUDE.md hard rule 14).

Then the step table: at CI, with an open pull request, no `CI result` and
"main merged in" false, the answer is the same as for a branch that does not
hold main (SF-MAIN-MERGE-1), never a plain wait. The review also asks that
SF-MAIN-MERGE-1 is built before the first batch.

## What it must prove

- The GitHub fact has a source with its date, or a sandbox measurement.
- A Pester test of `Get-SfNextStep`: at CI, no `CI result` and main not
  merged in gives the main-merge answer; with main merged in, it stays a
  wait.
- A mutation that drops the main-merged-in term fails a test.
