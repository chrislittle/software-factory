# SF-APP-HONEST-1: the app shows values as if the owner could change them or the factory used them

**OPEN.** Filed 2026-11-30 from the app review of what the owner can set. Kind: code and documents.

> **Open board** | Stage 1: pieces | 19 | **SF-APP-HONEST-1** | **The app and the schemas say the owner changes settings in the app, and show a model that nothing uses** |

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
  request (a description change, so no `schemaVersion` bump unless the
  schemas-and-contracts skill asks for one).
- Each screen that shows a setting names the file and the field that holds
  it, and how to change it.
- The Model column and the job panel say "Not used by the factory yet" until
  SF-MODEL-CHOICE-1 is done. A node test drives it.
- Each setting listed above has a row on its screen, with a node test.
- The catalog and the design's table match what was measured.
