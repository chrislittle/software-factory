# SF-WORKTYPE-SCRIPTS-ROLES-1: the registry asks three script paths of a coordinator, a decider and a scan, and nothing runs them

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: design and schema.

> **Open board** | Open work | 61 | **SF-WORKTYPE-SCRIPTS-ROLES-1** | **The registry names start, status and stop scripts for work types that never get a start record** |

## What it is

The `work-types` schema requires `scripts` (start, status, stop) in every
entry. The coordinator writes a start record only for a builder, a reviewer
and a security reviewer. A coordinator, a decider, the layer-2 scan and the
release security scan get none (design section 7, How a worker starts). So
the check of SF-WORKTYPE-SCRIPTS-1 asks nothing of them, and their script
paths name files that no part runs or checks.

The decider is the open case: design section 6 says the coordinator fires
it. Its item decides whether it gets a start record and scripts.

## What it must prove

- A decision in `docs/design.md` section 7: the schema makes `scripts`
  optional for a role with no start record, or the design says what runs
  them.
- If the schema changes: the `schemaVersion` bump, the samples, an entry in
  `docs/schema-changes.md`, and a test. Look at the version in the other
  open branches first (SF-WORKER-TIME-LIMIT-1, SF-MODEL-CHOICE-1 and
  SF-JOB-FACTS-1 change this schema too).
- The app's Work types screen shows no script path that nothing runs.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 13 (should fix): 18 catalogue entries name 54 scripts; 12 of them exist, and the install copies none. The built-in starter set is SF-WORKTYPE-STARTER-SET-1.
