# SF-REVIEW-MODE-1: the owner chooses in the settings file how the reviews of a target mix model families

**OPEN.** Filed 2026-12-16 from an owner decision. Kind: design, schema, code and sandbox run.

> **Open board** | Stage 1: pieces | 32 | **SF-REVIEW-MODE-1** | **The owner cannot choose whether a job's reviewer is of the builder's model family, of another family, or two reviewers of two families** |

## What is wrong

A job gets one reviewer, of the work type that routing chooses. The
settings file has no choice of how the review mixes model families. A
reviewer of the builder's own family can share its blind spot: another
session measured that reviewers of two families each found faults the other
did not find (SF-REVIEW-BAKEOFF-1, Measured outside the sandbox).

A second reviewer is a second paid review on each job. That cost does not
suit every target.

## The owner's decision (2026-12-16)

- How reviews mix model families is a choice of the owner, never a fixed
  rule. An owner chooses the way that suits the size and the budget of the
  target.
- The factory has a default.

## The choices (the maintainer's proposal; the design records the final words)

The settings file gets one field, with three values:

1. `same-family`: one reviewer, of the builder's model family. The lowest
   cost.
2. `other-family`: one reviewer, of a model family that is not the
   builder's. The same cost as `same-family`.
3. `two-families`: two reviewers, of two model families. The job goes to
   CI only when both say SHIP on the head commit. Each fix verdict goes
   back to the builder, as today.

The default: `other-family` when the registry has a reviewer work type of a
family that is not the builder's, because it costs no more. Else
`same-family`, and the status comment says that the builder and the
reviewer are of one family (SF-GAMING-REVIEW-1).

Rules that the field does not loosen:

- A trust path of the factory's own repository needs two families
  (SF-TRUST-CROSS-FAMILY-REVIEW-1), whatever the field says.
- The security pass on a risky path is not changed by the field.
- When the chosen value cannot be met (no reviewer work type of another
  family is enabled, or the family of a work type is Not known), the job
  waits for the owner with a plain reason. It never falls back in silence.

## What it depends on

- SF-MODEL-CHOICE-1: the model of a work type reaches its tool. Until it
  does, the family of a Copilot reviewer is a label only.
- SF-MODEL-FAMILY-GEMINI-1: the family rule knows Gemini.
- SF-REVIEW-BAKEOFF-1: a Copilot reviewer passes the bake-off.

## What it must prove

- The design first: section 7 and the settings file section name the
  field, the three values, the default and the wait.
- The schema change, with a `schemaVersion` bump, samples and a
  docs/schema-changes.md entry. A settings file of an older version reads
  as the default.
- Routing chooses the reviewers from the field, with a test for each value
  and for each wait, and a mutation check for each rule.
- With `two-families`, the step table moves a job to CI only on two SHIP
  verdicts on the head commit; a test where one says SHIP and one says fix.
- The guard's merge proof names each reviewer verdict it needs.
- The app shows the choice and the default on the settings screen, in
  plain words, with the cost said for each value.
- One sandbox run for each value.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

**Paused.** On 2026-12-16 the owner restated the scope freeze (design section 14.10): no new part starts until SF-FLOWS-1 records one end-to-end run. This item is paused under the freeze. Its branch stays. The work continues when the freeze ends, or when the owner says so.
