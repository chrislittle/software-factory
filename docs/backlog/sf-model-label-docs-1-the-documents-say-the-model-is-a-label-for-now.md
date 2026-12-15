# SF-MODEL-LABEL-DOCS-1: the design and the user guide show each work type's model as if the factory used it

**DONE 2026-12-15.** PR: docs/sf-model-label-docs-1-model-is-a-label-for-now.

Filed 2026-12-15 from the owner's question of how each role sets its model. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-MODEL-LABEL-DOCS-1** | 2026-12-15. **The design and the user guide say that the model of a work type is a label until SF-MODEL-CHOICE-1.** |

## What was wrong

The design's table of work types (section 7) and the user guide's Work
types page show a model for each work type. Neither said that no code of
the factory reads the field `model` to start a worker. A reader thinks that
the model shown is the model that runs. SF-MODEL-CHOICE-1 records the gap,
and SF-APP-HONEST-1 records it for the app, but the two documents did not.

## What it must prove

- Design section 7 says that the model is a label, and names where each
  tool's model is really set.
- The user guide's Work types page says the same, with a link to
  SF-MODEL-CHOICE-1.

## Done (2026-12-15)

- Design section 7: a paragraph after the table of work types, "The model
  is a label for now". It names where each tool's model is set today, and
  that the model family rule is the one reader of the field.
- User guide, Work types: one line that the model is a label for now, with
  a link to SF-MODEL-CHOICE-1.
- Tests: none added. The change is to documents only. The full suite ran
  for the ledger and the other gates.
- Mutation checks: none. No check was added.
- Found on the way: nothing new. The app's Model column is SF-APP-HONEST-1,
  and the fix of the field is SF-MODEL-CHOICE-1. Both stay open.
