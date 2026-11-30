# SF-COORDINATOR-SOURCE-1: the owner's other Claude Code routines can write comments the coordinator takes as its own

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1 (review round 1). Kind: design and code.

> **Open board** | Stage 1: pieces | 37 | **SF-COORDINATOR-SOURCE-1** | **Any routine of the owner can write a lock line, a worker start or a status comment that the coordinator trusts** |

## What it is

The coordinator counts a comment as its own when its login and its GitHub
App match a trusted source of kind coordinator (`Test-SfTrustedCommentAuthor`).
A routine's comment carries the owner's login and the GitHub App `claude`
(measured, SF-ROUTINE-PROBES-1). Every other Claude Code routine of the
owner, and the owner's own Claude Code sessions that post through the Claude
GitHub App, carry the same two values.

So such a routine can write a lock line (and take or release the lock), a
worker start record (and make the coordinator think a worker started), or a
status comment (and change what the step table reads). The same gap for
review verdicts is SF-VERDICT-SOURCE-1; this item is the coordinator's side.

## What it must prove

- A source for the coordinator's own comments that only the coordinator can
  produce (options as in SF-VERDICT-SOURCE-1), written in `docs/design.md`
  section 5 first.
- A Pester test: a lock line, a start record and a status comment with the
  owner's login and the GitHub App `claude`, but not from that source, count
  for nothing.
- A mutation for each of the three readers.

Found again by SF-SECURITY-REVIEW-1 (SR-01), 2026-11-29: start records, the status comment and lock lines are trusted by the same login rule, so any cloud worker can write them (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
