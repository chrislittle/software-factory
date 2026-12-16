# SF-READY-RULES-PROBE-1: record real answers of the two branch rule reads in a public sandbox

**OPEN.** Filed 2026-11-30 by SF-READY-PROOF-1. Kind: probe.

> **Open board** | Stage 1: pieces | 101 | **SF-READY-RULES-PROBE-1** | **The branch rule reader is tested only with answers shaped from GitHub's pages, not with answers GitHub gave** |

## What it is

SF-READY-PROOF-1 reads what the branch rules of main ask, from two GitHub
REST answers: "Get branch protection" and "Get rules for a branch". Its tests
use answers shaped from the documentation pages (read 2026-11-29), in
`tests/fixtures/branch-protection/`. No sandbox answer with rules is
recorded: the private sandboxes are on GitHub Free, and both reads answer
HTTP 403 there.

Not verified, and decided by this probe:

- that an absent `required_pull_request_reviews` or `required_status_checks`
  means "not required" in the classic answer (the reader reads it as not
  there, which says Missing, never Passed);
- that `allow_force_pushes` is always in the classic answer (the reader reads
  its absence as Not known);
- whether a ruleset in evaluate mode is listed by "Get rules for a branch";
- that GitHub honours per_page=100 on "Get rules for a branch": the paging in
  `Get-SfBranchProtectionState` stops on the first page with fewer than 100
  rules, so a smaller page size would end the read early. The probe records
  a paged answer.

## What it must prove

- On `factory-sandbox-public`, with the owner's go: one classic rule and one
  ruleset with the three needs, then one with each need left out. The answers
  of both reads are recorded into `tests/fixtures/branch-protection/` (names
  redacted), and the tests run on them.
- Each fact above is written into design section 13 as measured, with the
  date.
