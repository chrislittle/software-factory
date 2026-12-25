# SF-MODULE-WORDS-1: the words of the install and of the example data follow the sentence rules

**OPEN.** Filed 2026-12-24 by SF-APP-WORDS-1. Kind: code.

> **Open board** | Open work | 146 | **SF-MODULE-WORDS-1** | **No gate checks the sentences that the bootstrap and the readiness check show the owner** |

## What it is

SF-APP-WORDS-1 made one list of sentence rules
(`tests/fixtures/sentence-rules.json`) and two gates that read it. The gates
do not read these words, which the owner also reads:

- `src/SoftwareFactory/Private/bootstrap`: the plan, the report and the
  readiness check. `tests/unit/ModuleWords.Tests.ps1` leaves the folder out,
  because its text goes to the console and not to the app. With the folder
  in, the gate finds problems on 38 lines (measured 2026-12-24). Most are
  "was not read", "cannot be read" and "missing".
- `src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json`: the
  names and reasons of the starter registry, which the app shows. The app's
  gate reads the sample registry, not the catalog.
- `src/app/demo/demo-snapshot.json`: the example data of the demo.
- The `Write-Host` lines of `tools/*.ps1`.

## What it must prove

- `tests/unit/ModuleWords.Tests.ps1` reads `Private/bootstrap`, and each
  sentence there follows the rules. No refusal and no check changes, only
  words.
- A gate reads every text of the catalog and of the example data, but not the
  titles of issues and pull requests, with a planted case for each.
- A gate reads the lines that the tools print, with a planted case.
- Each new rule has a mutation check.
