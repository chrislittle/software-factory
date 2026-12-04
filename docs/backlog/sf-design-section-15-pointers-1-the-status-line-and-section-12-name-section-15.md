# SF-DESIGN-SECTION-15-POINTERS-1: the status line and section 12 of the design do not name section 15

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: documents. Waits for the merge of the branches that change section 12 and the status line of `docs/design.md`.

> **Open board** | Open work | 87 | **SF-DESIGN-SECTION-15-POINTERS-1** | **A reader of the design's status line and of its list of owner decisions does not learn that section 15 exists** |

## What is wrong

SF-FACTORY-EVOLVE-1 added design section 15, How the factory changes. Three
other branches were open at the same time, and they change section 12 and
other sections. So that item did not change two places:

- The status line at the top of `docs/design.md` lists each revision. It
  does not say "revised 2026-12-04 with how the factory changes (section
  15, SF-FACTORY-EVOLVE-1)".
- Section 12, Still the owner's to decide, has no row for the five
  decisions that section 15 lists in its own table.

## What it must prove

- The status line names section 15 and its item.
- Section 12 has one row that points to the table in section 15, or one
  row for each of its decisions. Section 15 keeps one sentence that says
  where the decisions are, so that no decision is written two times.
- `tests/unit/ReadmeQuickStart.Tests.ps1` passes: the heading of section 15
  does not change.
