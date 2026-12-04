# SF-ULTRAREVIEW-ENTRY-1: the catalogue has an entry for ultrareview as a paid reviewer

**OPEN.** Filed 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1. Kind: work types.

> **Open board** | Open work | 111 | **SF-ULTRAREVIEW-ENTRY-1** | **An owner with Claude cannot choose ultrareview as a deeper, paid reviewer, because the catalogue has no entry for it** |

## What it is

Design section 3a (New Claude features and the roles) decided on
2026-12-04 that ultrareview fits the reviewer role as a paid choice, to
prove and off. Ultrareview is `/code-review ultra`: a group of reviewer
agents in a cloud session on Anthropic's infrastructure. The
`claude ultrareview` subcommand starts one from a script, waits, and prints
the findings; `--json` prints them as data
(https://code.claude.com/docs/en/ultrareview, read 2026-12-04). It is a
research preview, so each fact is true only as of that date.

Its GitHub Copilot match is Copilot code review at Max, which has a
catalogue entry.

Facts the entry depends on, from the same page:

- It needs a claude.ai sign-in. An API key alone is not enough.
- Pro, Max and Ultra get three free runs, one time for each account. After
  that, usage credits pay, "typically $5 to $25" for each review.
- The subcommand ends with code 0 "with or without findings", and with
  code 1 when the review failed, stopped or passed its time limit.
- A diff above 500 changed files or 8,000 changed lines is refused.
- The shape of the `--json` output is not documented.

## What it must prove

- One catalogue entry: ultrareview, role reviewer, started on the PC and
  run in Anthropic's cloud, to prove, off. It says what pays for it and its
  cost for each review. Its sample and the contract tests pass.
- The schema version: look at `schemaVersion` in the other open branches
  before you take one.
- The start script runs `claude ultrareview <pull request> --json` with a
  fixed time limit. The call lives in the boundary folder (CLAUDE.md hard
  rule 2), and the tests mock it.
- The entry has a spend limit that the owner sets (CLAUDE.md hard rule 7).
  The coordinator starts no ultrareview above that limit. A test proves it.
- A pure function maps the exit code and the output to SHIP, FIX FIRST or
  Not known. Exit code 1, an output that does not parse and a refused diff
  are each Not known, never SHIP. Each case has a test and a mutation
  check. The function waits for the output shape that
  SF-ULTRAREVIEW-PROBE-1 records.
- The script never passes `--post`: that comment comes from the owner's
  account, which is the builder's identity (design section 5).
- Design sections 3a and 7 name the entry.
