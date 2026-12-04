# SF-SCHEMA-MOVES-1: each schema version step of a file that a target keeps has one tested move

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 85 | **SF-SCHEMA-MOVES-1** | **A schema change of the settings file or the registry can ship with nothing that changes a target's file to the new version** |

## What is wrong

Design section 15, The update job. A target keeps two files with a schema:
`.factory/settings.json` (`target-settings`) and `.factory/work-types.json`
(`work-types`). CLAUDE.md hard rule 1 asks for a version bump, a test and
an entry in `docs/schema-changes.md` for a schema change. Nothing asks for
the code that changes a target's file.

Today there is one such function: `ConvertTo-SfSettingsVersion2`, in the
plan code of the bootstrap. The registry has none: its reader still reads
version 1. The next version of either schema has no place to put its move,
and no test fails when the move is missing.

SF-FAIL-BEFORE-PASS-AFTER-1 (review round 1) built two parts of this item
for the settings file, in the plan code of the bootstrap:
`ConvertTo-SfSettingsVersion3`, the move of version 2 to version 3, and
`ConvertTo-SfSettingsNewestVersion`, which runs the moves in order. A test
holds the newest version they reach to the `const` of the schema
(`tests/unit/InstallNovice.Tests.ps1`). The registry has no move yet, and
the gate does not read `work-types`.

## What to build

- A move is one function with no external call. It takes the text of a
  file at version N, and the values that a rule gives for the new fields.
  It gives back the text at version N plus 1.
- Each move follows the rules that `ConvertTo-SfSettingsVersion2` already
  follows: it keeps each field that the owner wrote, in his order; it adds
  a field only when a rule gives the value; two runs give the same text;
  and the reader of the new version must accept the result.
- One function runs the moves in order, from the version of the file to
  the version that the release writes. It stops at a step with no move.
- A move that needs a value with no rule does not choose one. It names the
  setting, so that the update job can ask the owner.
- `ConvertTo-SfSettingsVersion2` becomes the first move, with no change to
  what the bootstrap does.
- A move for the registry from version 1 to version 2.

## What it must prove

- A gate test: for `target-settings` and `work-types`, each version step
  from 1 to the `const` of the schema has one move. A mutation check: a
  schema bump with no move fails the gate.
- For each move, Pester tests: the result passes the reader of the new
  version; each field of the old file is in the result with its value and
  its place; two runs give the same text. A mutation check for each rule.
- A Pester test: a file two versions behind goes through both moves, in
  order.
- A Pester test: a step with no rule for a required value gives the name
  of the setting, and no text.
- The tests of the bootstrap that cover the move to version 2 still pass,
  with no change to what they assert.
- `docs/schema-changes.md` says, in its **Old documents.** paragraph form,
  that the move is the answer for a file of the old version. The
  schemas-and-contracts skill gets the rule.
