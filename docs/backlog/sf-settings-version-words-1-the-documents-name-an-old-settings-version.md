# SF-SETTINGS-VERSION-WORDS-1: the documents say that the bootstrap moves a settings file to version 4, and it is version 9

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-BRANCH-REUSE-1 (review). Kind: docs.

> **Open board** | Open work | 47 | **SF-SETTINGS-VERSION-WORDS-1** | **The README, the agent guide and the design say settings version 4, while the bootstrap moves a version 1 file to version 9** |

## What is wrong

The bootstrap moves a version 1 settings file to version 9: its report says
"moves it to version 9" (`BootstrapPlan.ps1`). These places still say 4:

- `README.md`, section "Update the factory";
- `docs/agent-guide.md`, the list of what the plan of an update shows;
- `docs/design.md`: section 14 ("Settings version 1", and the line about a
  second run of the bootstrap) and the two tables of section 15 (the settings
  file, and the moves).

The owner and an agent read a version there that the plan does not show.
SF-ARCH-SCHEMA-TABLE-1 holds the same fault in the schema table of
`docs/architecture.md`.

## What it must prove

- Each place names the version that the module writes, or names no number.
- A test reads the newest settings version from the schema, and fails when
  one of these sentences names another version.
