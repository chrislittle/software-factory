# SF-PLAN-TABLE-1: one table says which GitHub, Claude and Copilot plan each part of the setup needs

**DONE 2026-12-24.** PR: docs/sf-plan-table-1-one-table-of-plans. Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 9). Kind: docs.

> **Open board** | Closed since this list was last checked | 1 | **SF-PLAN-TABLE-1** | 2026-12-24. **One page, `docs/plans.md`, says which GitHub, Claude and GitHub Copilot plan each choice needs, with a dated source or "not verified" in each cell** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 9) found
that the plan facts are spread over the design. For example, environment
secrets need a public repository or a paid plan (design lines 1953-1955,
2284-2287, `main` at c2fc9f2). An owner cannot see before the install
whether his plans are enough.

## What to do

- Write one table: each part of the factory (each role and each choice of
  tool), and the GitHub, Claude and GitHub Copilot plan it needs, for a
  public and for a private target.
- Cite each fact with its documentation page and the date read, or say it
  is not verified (hard rule 14).
- Point to the table from the setup guide (SF-OWNER-SETUP-GUIDE-1) and from
  the setup levels (SF-SETUP-LEVELS-1).

## What it must prove

- The table exists, with one row for each role and choice of the work-type
  catalogue.
- Each cell has a source with a date, or says "not verified".
- A unit test: each role and choice in the catalogue has a row in the table.

## Done (2026-12-24)

**What changed.**

- `docs/plans.md` is new. Its main table has one row for each of the 21
  entries of the work-type catalogue, with the Claude plan, the GitHub
  Copilot plan, and the GitHub plan for a public and for a private target.
  A second table has the GitHub features that more than one choice uses:
  rules of the default branch, environment secrets, GitHub Actions minutes,
  GitHub Apps and the merge queue (which the factory keeps off). A third
  table has the control panel. A short answer comes first.
- Pointers: the README (What you need, and the documentation map), the
  start of the user guide, and section 3a of `docs/design.md`.
  SF-OWNER-SETUP-GUIDE-1 and SF-SETUP-LEVELS-1 are not built, so each item
  file now says to point to the table.
- One plan fact was old. Section 3a of the design said that the ultrareview
  page does not name Team or Enterprise. The page now says that they get no
  free run. The design and SF-ULTRAREVIEW-PROBE-1 say it now.

**Sources.** The Claude pages were opened on 2026-12-24. The network of the
build session refused docs.github.com. So each GitHub fact is one that this
repository read before, with its old date, and every other GitHub cell says
"Not verified". SF-PLAN-TABLE-GITHUB-1 (new) reads those pages.

**A rule for the design as a source.** A cell can name the design only when
it says "None": what a part uses is a fact of the factory. The design is no
source for what a plan holds.

**Tests.** `tests/unit/PlanTable.Tests.ps1` (new, 22 tests) reads the keys,
the roles and the field `needs` from the catalogue. It failed first, because
the page was not there. `ProductNames.Tests.ps1` now reads `docs/plans.md`
too. No test can check that a page says what a cell says.

**Mutation checks: 23 applied, 23 caught.**

- The page: a row removed, a row doubled, an unknown choice, a wrong role,
  a Claude cell "None" where Claude is needed, a GitHub Copilot cell with a
  plan where none is needed, a GitHub Copilot cell "None" where it is
  needed, a date removed, a source removed, the merge queue row removed,
  the Actions minutes row removed, a link to a heading that is not there.
- The catalogue: an entry with a new key.
- The pointers: each of the four removed.
- The cell check: no read date, no real date, a future date, any website,
  the design as the source of a plan, an empty cell.

**Left out.** SF-PLAN-TABLE-GITHUB-1: the GitHub cells that say "Not
verified".
