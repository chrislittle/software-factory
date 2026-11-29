# SF-SETTINGS-2: the version limit "Must items in one area" has no definition of an area

**OPEN.** Filed 2026-11-28 by SF-SETTINGS-1. Kind: design and code.

> **Open board** | Open work | 50 | **SF-SETTINGS-2** | **The version rule cannot count Must items in one area, because nothing says what an area is** |

## What it is

Design section 8 limits each version to 3 Must items in one area, so that
changes do not pile onto one file. The settings file (SF-SETTINGS-1) holds the
limit (`versionLimits.<kind>.mustItemsInOneArea`), but no document says what an
area is: a folder of the target, a set of path patterns in the settings file,
or a line in each item file. Without it, the version rule (SF-VERSIONS-1)
cannot apply this limit.

The choice changes the design first: section 8, and section 9 if the areas
become a setting (a schema change of `target-settings`, v1 to v2).

## What it must prove

- `docs/design.md` says what an area is, and who writes it.
- If the areas are a setting: the schema change, its entry in
  `docs/schema-changes.md`, and a test that a file with each area changed
  gives a different count.
- A Pester test that 4 Must items in one area put the fourth into the next
  version, with a mutation of the limit.
