# SF-FIRST-TARGET-ORDER-1: the design does not say which real target comes first

**DONE 2026-12-15.** PR: docs/sf-first-target-order-1-small-target-first.

Filed 2026-12-15 from the owner's decision of 2026-12-14. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-FIRST-TARGET-ORDER-1** | 2026-12-15. **The design records that the first real target is small and starts from a design, and a large target comes later.** |

## What was wrong

Design section 10, stage 5 said only that the owner chooses the first real
target at cut-over. On 2026-12-14 the owner decided the order: a small
target first, and a large, complex project of the owner only after the
factory works the small one. The first test starts from a design for a new
repository. The design did not record this.

## What it must prove

- Section 12 has a row with the decision, its reason and what is not
  decided yet, with no project of the owner named (hard rule 11).
- Section 10 points to that row from the table of repositories and from
  stage 5.

## Done (2026-12-15)

- Design section 12: a row "The order of the real targets", with the
  reason and the open question (a public or a private new repository) and
  the recommendation (public, with its source).
- Design section 10: the table row of the first real target and stage 5
  point to that row.
- Tests: none added. The change is to documents only. The full suite ran
  for the ledger and the other gates.
- Mutation checks: none. No check was added.
- Found on the way: nothing new. Making the new repository is an owner
  step, asked for when the builder proofs of stage 1 are done.
