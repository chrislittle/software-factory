# SF-SETTINGS-FREEZE-1: the settings schema stays at one version until a real target uses it

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 13). Kind: design and schema.

> **Open board** | Open work | 24 | **SF-SETTINGS-FREEZE-1** | **The settings schema has ten versions and no real target, so each new field adds a move that nobody needs** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 13) found
that the settings schema went from version 2 to version 9 after the freeze
commit f74f588 (`main` at c2fc9f2). Version 10 followed on 2026-12-24 (SF-RISKY-GLOB-1). No real target has a settings file.
Each version adds a move, its tests and an entry in
`docs/schema-changes.md`. Only the sandbox repositories hold the older
versions.

## What to do

- Decide, with the owner, to keep one settings version until the first
  real target: a new field before then changes that version and needs no
  move.
- Write the rule in `docs/design.md` and in the schemas-and-contracts skill.
- Decide whether the moves for the old versions stay, and record why.

## What it must prove

- The rule is in `docs/design.md` and the schemas-and-contracts skill, with
  the owner's decision and its date.
- A unit test: the settings reader reads the sandbox settings files at the
  frozen version.
- The sandbox settings files are at the frozen version.
