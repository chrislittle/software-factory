# SF-SECURITY-REVIEWER-APP-1: a reviewer that shares the security reviewer's GitHub App can write a security pass

**OPEN.** Filed 2026-11-29 by SF-VERDICT-SOURCE-1. Kind: design and code.

> **Open board** | Open work | 92 | **SF-SECURITY-REVIEWER-APP-1** | **The reviewer and the security reviewer can share one identity, so the reviewer can write a security pass** |

## What it is

Design section 5 (One identity for each role) lets the reviewer and the
security reviewer share one GitHub App. Neither pushes a commit and neither
merges, so a builder still cannot write either verdict. But with one shared
identity, the reviewer run can post a `CLEAN` security pass on a risky path,
and the guard counts it. The guard's check of another role's identity
(`Get-SfOtherRoleLogin`) leaves the two verdict kinds out on purpose, so the
owner needs one App, not two.

Decide with the owner whether a risky path needs a second App for the
security reviewer, and when.

## What it must prove

- `docs/design.md` section 5 says whether the reviewer and the security
  reviewer may share an identity, for each kind of target.
- If they may not: a Pester test of the guard, with factoryMergesByItself
  true, refuses a security pass whose login is also a reviewer source's
  login; a mutation check.

Found again by SF-SECURITY-REVIEW-1 (SR-01), 2026-11-29: a cloud worker can write a `Verdict: CLEAN` security pass as the trusted security reviewer (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
