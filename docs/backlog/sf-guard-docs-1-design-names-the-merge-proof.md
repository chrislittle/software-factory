# SF-GUARD-DOCS-1: the design and the contracts skill name the merge proof

**DONE 2026-11-28.** PR: feat/sf-guard-1-the-guard. Filed 2026-11-28 by SF-GUARD-1. Kind: docs.

> **Open board** | Closed since this list was last checked | 1 | **SF-GUARD-DOCS-1** | 2026-11-28. **The design and the contracts skill name the merge proof, and say the guard runs again at the merge call.** |

## What it is

SF-GUARD-1 added a fifth document that crosses a part boundary: the merge
proof (`schemas/merge-proof.schema.json`), from the coordinator to the guard.
`docs/design.md` section 5 ("Merging") and the table in the
schemas-and-contracts skill name only four documents. While SF-GUARD-1 was
built, both files belonged to another open branch, so SF-GUARD-1 did not
change them. That branch has merged.

To do:

- name the merge proof in design section 5, with the rule that a null value
  is Not known and refuses;
- add the merge proof row to the skill's table (writer: the coordinator;
  reader: the guard);
- run `tools/Update-SfCopilotInstructions.ps1` if the skill's description
  changes.

## What it must prove

- `docs/design.md` section 5 and the schemas-and-contracts skill name
  `merge-proof`, and `tests/unit/CopilotInstructions.Tests.ps1` passes.

## Done (2026-11-28)

Done in the SF-GUARD-1 fix round, in the same branch. `docs/design.md` section 5
(Merging) names the merge proof: the coordinator writes it fresh from GitHub, a
null is Not known, the risky paths come from the settings file through the one
classifier (with the old path of each renamed file), and a record counts only
from a trusted source of the settings file. A new line says that the guard runs
again on the head at the merge call and never reuses an earlier decision. The
schemas-and-contracts skill has a Merge proof row. The skill's name and
description did not change, so the Copilot files need no new run of the tool.
