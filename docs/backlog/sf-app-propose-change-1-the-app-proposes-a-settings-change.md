# SF-APP-PROPOSE-CHANGE-1: the owner cannot change a setting, a work type or a rule from the app

**OPEN.** Filed 2026-11-30 from the app review of what the owner can set. Kind: design, schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 31 | **SF-APP-PROPOSE-CHANGE-1** | **To change a setting, a model or a rule, the owner must edit a JSON file in the target by hand** |

## What is wrong

Models, limits, routing order, version limits and the other parameters change
over time. Today the owner changes each one by an edit of
`.factory/settings.json` or `.factory/work-types.json` on main, with no
preview, no check and no review. The app shows these values but cannot change
them.

## The approach (recommended 2026-11-30, the owner's to confirm when the freeze ends)

The `.factory/` files stay the only source. The app gets a "Propose a change"
dialog on the Settings, Work types, Routing rules and Version rules screens:

- fixed fields only (on or off, order, limit, model and effort from an
  allowed list, version in work, version limits, the definitions of
  SF-JOB-FACTS-1);
- the dialog shows the value before and after, with Cancel and Escape
  (hard rule 10);
- Start-SfApp opens a branch and a draft pull request in the target with the
  change, and does nothing else. The app never commits to main and never
  moves a job.

The pull request gets CI, the review and the security pass, because
`.factory/**` is a risky path. A revert pull request is the way back.

## What it must prove

- The design first: the new app action, its schema, and the rule that the
  app only proposes.
- The app-action schema change with a `schemaVersion` bump.
- node tests: the dialog builds the exact change, shows before and after,
  and Cancel and Escape write nothing; a failed write shows Not known.
- Pester tests of the branch and pull request writer, with its call in the
  external call folder.
- The security pass, and a Claude Security branch scan by the owner (it
  adds a write to GitHub).
- A sandbox run: a proposed model change becomes a pull request in
  `factory-sandbox`.
