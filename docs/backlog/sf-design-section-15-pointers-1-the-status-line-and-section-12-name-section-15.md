# SF-DESIGN-SECTION-15-POINTERS-1: the status line and section 12 of the design do not name section 15

**DONE 2026-12-04.** PR: docs/sf-factory-evolve-1. Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-DESIGN-SECTION-15-POINTERS-1** | 2026-12-04. **The status line and section 12 of the design now name section 15.** |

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

## Done (2026-12-04)

The branches that changed section 12 were merged while SF-FACTORY-EVOLVE-1
was in review, so its fix round did this item in the same branch.

- The status line of `docs/design.md` says "revised 2026-12-04 with how the
  factory changes (section 15, SF-FACTORY-EVOLVE-1)".
- Section 12 has five rows that name section 15. The table of the same
  decisions in section 15 is gone: one sentence there points to section 12.
- Section 9 names the pin as two settings and points to section 15.

Tests: `tests/unit/ReadmeQuickStart.Tests.ps1` passes, and the heading of
section 15 did not change. No rule was added, so there is no mutation
check (0 applied).
