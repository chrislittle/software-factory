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
  builder's model is "to be measured", but in the one run of
  SF-COPILOT-CLI-1 an organization setting fixed it; the design's
  table of workers says the reviewer is "Claude Opus" and "to be proven", while the catalog says Claude Opus 5.5 on the PC.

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

**The independent review: FIX FIRST, four to fix and three notes. Each is
fixed, with a test:**

1. A settings file with no `mergeCall` said "No part makes the merge call."
   That was false: the reader's default leaves the merge to the owner's merge
   command. Both sentences now say "You merge with your merge command." The
   other "Not set" sentences (control issue, gaming check, test record check,
   complexity) were followed from the reader's default to its user, and hold.
2. The user guide said that a change to an unused value changes nothing. It
   now says that the file must keep its form.
3. The registry's `product` had no reader and no mark. The test now finds the
   fields with no reader. It found `measuredBy` too: the bootstrap reads that
   one only from its own catalogue.
4. A missing required value said "Off" in the Live view by place, and "None"
   for the CI runners and for a builder's limit. Siblings with the same
   defect, also fixed: a missing `canDo` said "Any job with no special need",
   a missing `proof` said "Gets jobs", and a work type with no known role or
   place was on no screen, with its jobs.
5. A key that every object inherits printed function source. One helper
   (`wordOf`) reads the word tables of file and status values.
6. A list with an object printed "[object Object]". It says "Not known".
7. The words about SF-COPILOT-CLI-1 say only what its one run records.

The review also found a defect that was there before: an empty entry in the
later release steps broke the Releases screen. It is the same kind, so it is
fixed here, with a test. The review-traps skill has one new kind: a "Not set"
sentence written without the reader's default.

**Mutation checks of this round.** 41 applied, 41 caught. Three passed at
first, because a test's status document was not read; the test is corrected.

**The re-check: two more to fix. Each is fixed:**

1. The user guide said that the factory uses the default of a field that is
   "Not set". That is false for a field that nothing uses, such as a version
   limit. The sentence is removed.
2. The test's matcher missed the form `$item.Entry['<field>']`, which the
   module uses. It now finds each form in the module. A second matcher
   refuses a marked field that any code names in quotes or after a dot, so a
   form that nobody listed fails the test.

**Mutation checks of the re-check.** 11 applied, 11 caught: five planted reads,
one reader removed, and five changes to the matchers.

**The last note of the reviewer.** The second matcher could fail another
change that reads another document with a field of the same name. Its message
now says what to do. Its exceptions are one table, one line for each document,
by the name of its variable or of its file, in any order. Planted cases show
that an exception works, and that a true reader still fails. Mutation checks:
8 applied, 8 caught. One passed at first (an exception for every field) and got a
test. The words of the message have no mutation: they show only in a failure.

**Looked at** in Chromium with the demo, at 1280 and 600 pixels wide.

**Left for other items:** SF-SCHEMA-DESCRIPTION-VERSION-1 (above),
SF-SETTINGS-UNUSED-1 (new: settings that no part uses),
SF-TEST-ONE-FILE-PROMPT-1 (new: a run of one test file waited for the keyboard), and SF-GUIDE-IMAGES-1
(11 pictures of the user guide show the old screens).
