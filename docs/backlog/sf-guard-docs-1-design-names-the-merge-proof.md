# SF-GUARD-DOCS-1: the design and the contracts skill name the merge proof

**OPEN.** Filed 2026-11-28 by SF-GUARD-1. Kind: docs.

> **Open board** | Open work | 20 | **SF-GUARD-DOCS-1** | **The design and the contracts skill do not yet name the merge proof the guard reads** |

## What it is

SF-GUARD-1 added a fifth document that crosses a part boundary: the merge
proof (`schemas/merge-proof.schema.json`), from the coordinator to the guard.
`docs/design.md` section 5 ("Merging") and the table in the
schemas-and-contracts skill name only four documents. Both files belong to
the open branch `chore/schema-changes-wording` while SF-GUARD-1 is open, so
SF-GUARD-1 did not change them.

After that branch merges:

- name the merge proof in design section 5, with the rule that a null value
  is Not known and refuses;
- add the merge proof row to the skill's table (writer: the coordinator;
  reader: the guard);
- run `tools/Update-SfCopilotInstructions.ps1` if the skill's description
  changes.

## What it must prove

- `docs/design.md` section 5 and the schemas-and-contracts skill name
  `merge-proof`, and `tests/unit/CopilotInstructions.Tests.ps1` passes.