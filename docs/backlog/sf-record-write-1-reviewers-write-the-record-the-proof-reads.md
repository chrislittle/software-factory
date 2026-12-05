# SF-RECORD-WRITE-1: the reviewers write the record line the merge proof reads, and the security reviewer gives CLEAN

**DONE 2026-12-05.** PR: feat/sf-record-write-1. Filed 2026-11-29 by SF-MERGE-PROOF-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RECORD-WRITE-1** | 2026-12-05. **Each reviewer posts its own record with the record line of its start record, and the security reviewer says CLEAN** |

## What it is

SF-MERGE-PROOF-1 reads a review, a security pass or a layer-2 scan record
from a comment on the job ticket (design section 5, How the coordinator
builds the merge proof). The first line is `Verdict: <verdict>`, and one line
is `<!-- software-factory:record kind=<kind> commit=<commit id> -->`.

Two things do not match it yet:

- No reviewer, security reviewer or coordinator writes the record line. The
  agent templates of the bootstrap
  (`src/SoftwareFactory/Templates/bootstrap/agents/`) give only the verdict
  line, and no part posts the report to the job ticket.
- The security reviewer's template gives `Verdict: SHIP` or
  `Verdict: FIX FIRST`. The guard accepts a security pass only when its
  verdict is exactly `CLEAN`. So a correct security pass is refused.

Decide who posts each record (the coordinator from the worker's report, or
the worker itself), and make the security reviewer's words and the guard's
`CLEAN` one word. SF-SCAN-RECORD-1 and SF-VERDICT-SOURCE-1 may change the
record form; this item makes the writers match whatever form they leave.

## What it must prove

- A test that the record the coordinator posts is read back by
  `Get-SfMergeProofRecord` as the right kind, verdict and commit.
- A test that a security pass with no findings reaches the guard as `CLEAN`.
- The bootstrap's agent templates and the factory's own agents say the same
  first line, and a test holds them together.

Found again by SF-SECURITY-REVIEW-1 (SR-06), 2026-11-29: the security reviewer template writes `Verdict: SHIP` and no template writes the record line. The review asks for one contract test that builds a reviewer comment from the template's own words and gives it to `Get-SfJobRecord` and the guard, so a template and its reader cannot drift (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

Added by SF-GAMING-REVIEW-1, 2026-12-04: the review record also carries one
line `Gaming: solves the problem` or `Gaming: games the checks` (design
section 5, The gaming answer). The bootstrap's reviewer template writes it
as the third line of the report. The part that posts the review record must
keep that line, and only one such line, in the same comment as the verdict
and the record line.
