# SF-STEP-GUARD-JOIN-1: the step table reads the guard's decision by the guard-decision schema

**OPEN.** Filed 2026-11-28 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Stage 1: pieces | 16 | **SF-STEP-GUARD-JOIN-1** | **The step table reads the guard's answer by field names that the guard's schema does not fix yet** |

## What it is

SF-STEP-TABLE-1 was built while SF-GUARD-1 was open. The step table takes the
guard's answer as `@{ decision = allow|refuse; commit; reasons }` and merges
only on `allow` for the head commit. The guard's schema `guard-decision` is
SF-GUARD-1's, and its field names may differ. A field the step table reads
that no writer writes is a defect (review-traps).

## What it must prove

- The step table reads `schemas/samples/guard-decision*.json` through the
  guard's own writer, or the sample, and a test fails when a field it reads
  is missing.
- An allow for another commit still asks the guard again; an unknown answer
  is still Not known (the tests in `tests/unit/StepTable.Tests.ps1` keep
  passing on the guard's real document).
