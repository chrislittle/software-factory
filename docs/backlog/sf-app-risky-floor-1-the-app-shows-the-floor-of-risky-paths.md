# SF-APP-RISKY-FLOOR-1: the app shows the floor of risky paths beside the risky paths of the settings file

**DONE 2026-12-24.** PR: fix/sf-app-risky-floor-1-the-app-shows-the-floor. Filed 2026-11-30 by SF-RISKY-FLOOR-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-RISKY-FLOOR-1** | 2026-12-24. **The Settings and Routing rules screens show the factory's own risky paths, which always need the security pass** |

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

## Done (2026-12-24)

**What was out of date in this item.** The floor has 28 paths today, not the
8 above: SF-RISKY-FLOOR-2 added the files of other agent tools. SF-APP-HONEST-1
had put one sentence on the Routing rules screen: the factory has risky paths
of its own. It named no path. The Settings screen still said "None".

**What changed:**

- The Settings and the Routing rules screens have a part "The factory's own
  risky paths". It shows each path of the floor. It says that a change to one
  of them always needs the security pass, and that the settings file cannot
  remove one. It shows also when the app could not read the settings file.
- The first row of the settings file's risky paths is now "Security pass list
  of the settings file". When it is empty, it says "No path in this list. The
  factory's own risky paths and the layer-2 scan paths always need the
  security pass.", and not "None".
- A path of the layer-2 list needs the security pass too
  (`Test-SfRiskyPath`). The Settings row now says so. The Routing rules
  screen said it already.
- `tests/fixtures/risky-path-floor.json` holds the floor. The list that was
  written in `Settings.Tests.ps1` is gone: that test reads the fixture. A
  change of the floor in the module fails there, and the message names the
  fixture and the app's list. Then the node test fails until the app matches.
- The design and the user guide match.

`Get-SfRiskyPathFloor` and the classifier did not change. The app got no
control, no read and no write.

**Tests.** `tests/js/app-risky-floor.test.js` (6 tests). The first
version of its tests failed before the change, and the test of the four
combinations failed before the new words. One Pester
test in `Settings.Tests.ps1` holds the module. Three tests of
`app-honest.test.js` have the new words of the rows.

**Mutation checks.** 20 applied, 20 caught: one entry less and one more in the
app's list and in the module's, one entry less in the fixture (each suite
apart), another case in the module, the floor removed from each screen, the
floor shown only when the settings are read (each screen), a part of the floor
only, the words about the settings file removed, "None" for an empty list
(each screen), a wrong list read as empty (each screen), a filled list read
as empty, the old layer-2 words, and a button in the floor.

**Looked at** in Chromium with the demo, at 1280 and 600 pixels wide, with
empty and with filled lists.

**The independent review: FIX FIRST, one to fix and two notes. Each is
closed:**

1. With an empty security pass list and a filled layer-2 list, the app said
   that no path in the settings file needs the security pass. The next row
   showed one. The row now names its list, and its words are true for each
   combination of the two lists. A test drives the four combinations on both
   screens.
2. No test covered the floor on Routing rules when the registry is not read.
   A test does now. The code was right.
3. The app shows the floor of its own factory version. A target whose module
   copy is another version can have another floor. SF-FACTORY-VERSION-CHECK-1
   now says so. Nothing is built for it here.

**Mutation checks of this round.** @@ applied, @@ caught: the old row name,
the old words of an empty list, "None" for an empty list (each screen), a
filled list read as empty, a wrong list read as empty (each screen), the old
layer-2 words, the risky paths removed from Routing rules when the registry
is not read, and the floor shown only when the settings are read.

**Left for other items.** SF-FACTORY-VERSION-CHECK-1 (above). The pictures `settings.png` and `routing-rules.png`
of the user guide show the old screens: SF-GUIDE-IMAGES-1, open, names both.
