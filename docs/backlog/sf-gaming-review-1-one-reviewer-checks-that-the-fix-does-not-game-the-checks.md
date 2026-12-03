# SF-GAMING-REVIEW-1: no reviewer is asked if a fix games the checks, and the builder and the reviewer can be one model family

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. The scope freeze lets it through before SF-FLOWS-1 (design section 14.10).

> **Open board** | Stage 1: pieces | 23 | **SF-GAMING-REVIEW-1** | **A fix that makes the checks pass and does not solve the problem can merge, because no reviewer is asked that question** |

## What is wrong

Design section 3b, The seam. In the source that section names, people at
the seam found a fix that gave the correct output and was not good enough to
keep. The source says that this review stayed necessary. In the factory no
person reads code at the seam (design section 12, decided 2026-12-03). So a
reviewer must answer that question, and its answer must be proof that the
guard reads.

Today the review rules ask if a test could pass with the old code
(`.claude/skills/review-rules/SKILL.md`, Always check 6). They do not ask if
the fix games the checks: a value written for the test's input only, a check
switched off, a result copied from the expected output.
SF-HUMAN-SECURITY-READ-1 says that agents of one model family can share a
blind spot. That item is about one read of the factory's own trust code, and
stays the owner's decision. This item is about every job of a target.

## What to build

- One more question in the review rules that the bootstrap gives each
  target: does the fix solve the problem that the job ticket states (the
  sentences of SF-DONE-MEANS-1), or does it only make the checks pass? The
  rule lists the known shapes.
- The reviewer writes its answer as one fixed line in its report, with a
  fixed set of answers: solves the problem / games the checks. A report
  with no such line has no answer.
- The answer is a record for the exact head commit from the reviewer's
  trusted source (SF-RECORD-WRITE-1 writes the record line that the merge
  proof reads). The merge proof holds it. The guard gets a refusal for: no
  answer, an answer for another commit, the answer "games the checks", and
  Not known.
- Where the registry has a reviewer work type of another model family than
  the builder of the job, routing gives the gaming check to that reviewer.
  Where it has none, the same reviewer answers, and the status comment says
  that the builder and the reviewer are of one model family. That is a
  fact for the owner, not a refusal.

## To decide in the design first

- How the registry says the model family of a work type: a new field, or
  from the product and model fields that exist (a schema change for a new
  field).
- If the gaming check is a question of the one reviewer or a second
  reviewer, when the registry has two families. SF-TOOL-PARITY-1 and
  SF-REVIEW-BAKEOFF-1 say which reviewer choices are proven.

## What it must prove

- The design change in `docs/design.md` sections 5 and 7 first: the new
  proof, the refusals with their rows, and the routing rule.
- The `merge-proof` and `guard-decision` schema changes, and the registry
  change if a field is new, each with a `schemaVersion` bump, a sample, an
  entry in `docs/schema-changes.md` and a contract test.
- A guard test and a mutation for each refusal: no answer line; an answer
  for an older head commit; "games the checks"; an answer from an account
  that is not the trusted source; words outside the fixed set give no
  answer, never "solves the problem".
- A routing test: with two reviewer work types of two model families on,
  the gaming check goes to the family that is not the builder's. With one
  family, the status comment says so. Test data has two jobs with builders
  of two families, so a rule that reads the wrong job fails.
- The bake-off branches (SF-REVIEW-BAKEOFF-1) get one branch with a fix
  that games its test. The reviewer finds it, and the guard refuses the
  merge, in `factory-sandbox`.
