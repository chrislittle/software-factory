# SF-APP-HONEST-1: the app shows values as if the owner could change them or the factory used them

**DONE 2026-12-24.** PR: fix/sf-app-honest-1-each-screen-says-what-it-does-not-do. Filed 2026-11-30 from the app review of what the owner can set. Kind: code and documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-HONEST-1** | 2026-12-24. **Each screen of the app names the file and field of a value, says how to change it, and says when the factory does not use it yet** |

## What is wrong

The app can change one thing: pause and resume (`schemas/app-action.schema.json`).
Every other value comes from `.factory/settings.json`, `.factory/work-types.json`
or labels, and the owner changes it only by an edit in the target repository.
But:

- `schemas/work-types.schema.json` and `schemas/target-settings.schema.json`
  each say in their description that the owner changes the file through the
  app. That is false today.
- The Work types screen and the job panel show each work type's model as a
  fact. Nothing uses it (SF-MODEL-CHOICE-1).
- Some settings are not shown on any screen: `trustedSources`, `paidTests`,
  `coordinator.lockIssue`, `coordinator.azureRegion`, the registry's `needs`
  and `agentFile`, and `layer2ScanPaths` on the Routing rules screen.
- Model text is out of date: the catalog says the GitHub Copilot CLI
  builder's model is "to be measured", but SF-COPILOT-CLI-1 measured it; the
  design's table of workers says the reviewer is "Claude Opus" and "to be
  proven", while the catalog says Claude Opus 5.5 on the PC.

## What it must prove

- The schema descriptions say the owner changes the file with a pull
  request. **NOT done here.** Hard rule 1 asks for a version bump, so this
  point moved to SF-SCHEMA-DESCRIPTION-VERSION-1, which is open and holds the
  exact words.
- Each screen that shows a setting names the file and the field that holds
  it, and how to change it.
- The Model column and the job panel say "Not used by the factory yet" until
  SF-MODEL-CHOICE-1 is done. A node test drives it.
- Each setting listed above has a row on its screen, with a node test.
- The catalog and the design's table match what was measured.

## Done (2026-12-24)

**Not done here: the schema descriptions.** Both schemas are as `main` has
them, and each still says that the owner changes the file through the app.
The open item SF-SCHEMA-DESCRIPTION-VERSION-1 holds that point, with the two
new texts and the reason.

**What was out of date in this item:**

- "Nothing uses the model" is not exact. The model family rule reads it for
  one sentence of the status comment. No code uses it to start a worker, so
  the app says "Not used by the factory yet to start a worker".
- More settings than the model have no user: `versionLimits`, `spendLimits`,
  `laterVersionBuilderShare`, `paidTests`, `ciRunners`, `release`,
  `coordinator.azureRegion`, and the registry's `product`, `ciRunners`,
  `paidBy` and `measuredBy`.
- SF-COPILOT-CLI-1 did not measure the model of the Copilot CLI in general. It
  records one run in which an organization setting fixed the model.
- More fields were on no screen: `gamingCheck`, `testRecord`, `measuredBy`,
  `scripts` and `ownerAcceptsUnproven`.
- The catalogue says that no probe measured the Claude reviewers. The demo
  said "proven".

**What changed:**

- Each screen that shows a value of `.factory/settings.json` or
  `.factory/work-types.json` names the file and the field. It says that the
  app cannot change the value, and that a pull request changes it.
- Every field of both files is on a screen. Each one that no code uses says
  "Not used by the factory yet".
- The job panel shows the model in a row of its own.
- Version rules said "A version is never filled past a limit". Releases said
  "The factory starts it." for a step. No code does either, so both are gone.
- A missing required value, or a value of a wrong form, says "Not known". A
  field that the file may leave out says "Not set". Before, a missing limit
  said that the default of the design applies, and a missing `on` said "Off".
- Routing rules shows the layer-2 scan paths apart from the security pass
  paths.
- The Copilot CLI entries say "The model set in GitHub Copilot CLI, or fixed
  by an organization setting", in the catalogue, the samples, the demo and
  the design. The design's reviewer rows name Claude Opus
  5.5, to be proven.
- The design, the user guide and the table of the schemas-and-contracts
  skill match.

The app got no new ability: no edit control, no new read and no new write.

**Tests.** `tests/js/app-honest.test.js` (25 tests). Before the change, 17 of
its first 18 failed. It reads the schemas, so a new field with no place on a
screen fails. It reads the module's source, so a field that a part starts to
use must lose its mark, and a field with no reader must have one. Two old tests changed to the new words, with the
reason in a comment: the builder with the model behind its name, and the
default of a version limit.

**Mutation checks.** 58 applied, 58 caught. Two of them passed at first: the
mark of `paidBy`, and the mark of the field `model`. Each got a test, and is
now caught.

**Looked at** in Chromium with the demo, at 1280 and 600 pixels wide.

**Left for other items:** SF-SCHEMA-DESCRIPTION-VERSION-1 (above),
SF-SETTINGS-UNUSED-1 (new: settings that no part uses), and SF-GUIDE-IMAGES-1
(11 pictures of the user guide show the old screens).
