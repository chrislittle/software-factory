# SF-APP-RISKY-FLOOR-1: the app shows the floor of risky paths beside the risky paths of the settings file

**OPEN.** Filed 2026-11-30 by SF-RISKY-FLOOR-1. Kind: code.

> **Open board** | Open work | 96 | **SF-APP-RISKY-FLOOR-1** | **The app lists only the risky paths of the settings file, and not the floor of risky paths that always needs the security pass** |

## What it is

SF-RISKY-FLOOR-1 added a floor of risky paths to the factory's classifier
(design section 5, Merging). The settings file can add paths to it, and
nothing can remove one. The floor is `.github/**`, `.factory/**`,
`.claude/**`, `CLAUDE.md`, `**/CLAUDE.md`, `AGENTS.md`, `**/AGENTS.md` and
`CONTRIBUTING.md`.

The app shows the risky paths in two places in `src/app/index.html`:

- the Settings screen row "Paths that need the security pass";
- the Routing rules screen, "Risky paths, from the settings file".

Both read `risk.securityPassPaths` of the settings file only. With both
lists empty, the Settings screen says "None", but the floor still needs the
security pass. That sentence is not true for the owner.

The fix shows the floor beside the settings' list, with words that say the
settings cannot remove it. The floor is one rule in two languages, so the
module and the app read one fixture in `tests/fixtures/` (AGENTS.md section
1, item 7).

## What it must prove

- A node test: with both settings lists empty, the Settings screen and the
  Routing rules screen show each floor path, and never "None" for the paths
  that need the security pass.
- A fixture in `tests/fixtures/` holds the floor. A Pester test holds
  `Get-SfRiskyPathFloor` to it, and a node test holds the app's list to it.
- A mutation that removes one entry from the app's list makes the node test
  fail.
