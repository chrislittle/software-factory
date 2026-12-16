# SF-GAMING-ROUTE-1: the gaming question goes to the one reviewer, also when the registry has a reviewer of another model family

**OPEN.** Filed 2026-12-04 by SF-GAMING-REVIEW-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 24 | **SF-GAMING-ROUTE-1** | **The gaming question goes to the one reviewer, even when a reviewer of another model family than the builder is on** |

## What is wrong

SF-GAMING-REVIEW-1 built the gaming answer: one line of the review record,
read by the guard when main's settings file has `gamingCheck` true (design
section 5, The gaming answer). Agents of one model family can share a blind
spot (design section 7, The model family of a work type). Today the status
comment only says when the builder and the reviewer are of one family. The
coordinator starts the first usable reviewer (`Get-SfStartWorkType`), and
that reviewer answers the gaming question, whatever its family.

The owner decided on 2026-12-04 that the routing goes into this new item.

## What to build

- Decide in `docs/design.md` first: a second reviewer that answers only the
  gaming question, or the review itself given to the other family.
- When the registry has a usable reviewer of another family than the
  job's builder, the coordinator starts that reviewer for the gaming
  question. With none, the one reviewer answers, as today.
- The merge proof reads the gaming answer from the reviewer that the
  coordinator started for it, and only from that trusted source.

## What it must prove

- A routing test with two reviewer work types of two model families on:
  the gaming question goes to the family that is not the builder's. Test
  data has two jobs with builders of two families, so a rule that reads the
  wrong job fails.
- With one family, the one reviewer answers, and the status comment says
  that the builder and the reviewer are of one model family.
- A kill-resume test for the new start: no reviewer starts twice.
- A mutation for each new rule.

## Note from SF-OUTSIDE-FINDINGS-1 (2026-12-16)

Another session measured, on one branch, a Claude reviewer and GPT-6.1 Sol
in the local Copilot CLI reviewing the same diff. Each found must-fix
faults that the other did not find (issue 128 of this repository;
SF-REVIEW-BAKEOFF-1 has the numbers). It is one branch, so it supports
this item and proves nothing alone.
