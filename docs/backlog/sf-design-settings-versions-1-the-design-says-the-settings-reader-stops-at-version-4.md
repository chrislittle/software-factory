# SF-DESIGN-SETTINGS-VERSIONS-1: the design says that the settings reader and its moves stop at version 4

**OPEN.** Filed 2026-12-24 by SF-RISKY-GLOB-1 (review). Kind: docs.

> **Open board** | Open work | 50 | **SF-DESIGN-SETTINGS-VERSIONS-1** | **The design says that the factory reads settings versions 2 to 4, and the factory reads versions 2 to 10** |

## What is wrong

The settings file is at version 10. The reader reads versions 2 to 10, and
the bootstrap runs one move for each step to version 10. These places in
`docs/design.md` still describe version 4:

- The bootstrap section, "Settings version 1.": the pull request moves the
  file to version 4, and a new settings file is version 4.
- Section 15, the facts of today: the bootstrap changes a version 1 file to
  version 4, the settings reader reads versions 2, 3 and 4, and the registry
  reader reads versions 1 and 2. The registry reader also reads version 3.
- Section 15, the table "What the pull request holds": the moves end at
  version 4, and the registry reader reads version 1 only.
- Section 15, the table of what is built, "A move for each schema version
  step": three moves.

Each new schema version makes these sentences wrong again, and no test finds
it.

## What it must prove

- Each of these places agrees with `Read-SfTargetSettings`,
  `ConvertTo-SfSettingsNewestVersion` and `WorkTypeRegistry.ps1`.
- The design names a version in one place only, or points to
  `docs/schema-changes.md`, so a new version changes one sentence.
- A test reads that place and the schemas, and fails when they disagree.
- A search of the design for `version 4` and `versions 2, 3 and 4` finds no
  other sentence about the newest settings version.
