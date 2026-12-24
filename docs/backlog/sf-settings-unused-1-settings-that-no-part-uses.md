# SF-SETTINGS-UNUSED-1: some settings have no part that uses them and no item that makes one

**OPEN.** Filed 2026-12-24 by SF-APP-HONEST-1. Kind: design, code and schema.

> **Open board** | Open work | 144 | **SF-SETTINGS-UNUSED-1** | **Some settings do nothing, and no work item says when they will: each gets a part that uses it, or goes away** |

## What it is

SF-APP-HONEST-1 compared each field of `.factory/settings.json` and
`.factory/work-types.json` with the code of the module. These fields are
required or allowed by the schemas, and no code uses them after the reader
checked their form:

| File | Field | An item that would use it |
|---|---|---|
| settings | `versionLimits` | SF-VERSIONS-1 |
| settings | `spendLimits` | SF-SPEND-LIMIT-1 |
| settings | `laterVersionBuilderShare` | none found |
| settings | `paidTests` | none found |
| settings | `ciRunners` | none found |
| settings | `release` | none found |
| settings | `coordinator.azureRegion` | none found |
| registry | `product` | none found |
| registry | `ciRunners` | none found |
| registry | `paidBy` | SF-ROUTE-PATHS-1 names it |
| registry | `measuredBy` | none found |

The app says "Not used by the factory yet" beside each one (the list
`NOT_USED_YET` in `src/app/index.html`). That is true, but the owner still
fills in values that do nothing.

`product`, `paidBy` and `measuredBy` can stay as facts that only the app shows:
that is one possible decision. The bootstrap reads `measuredBy` from its own
catalogue, never from the target's file.

A value with no user must still keep its form. A missing `spendLimits`, for
example, makes the reader refuse the whole settings file.

This is not a defect that stops the first end-to-end run, so the scope freeze
(design section 14.10) keeps it for later.

## What it must prove

- Each field in the table with "none found" has a decision: a part uses it, an
  open item is named for it, the design says that it is a fact for the owner only,
  or a schema version removes it (with an entry in
  `docs/schema-changes.md` and a test).
- `tests/js/app-honest.test.js` passes with the list `NOT_USED_YET` as the
  decision leaves it.
