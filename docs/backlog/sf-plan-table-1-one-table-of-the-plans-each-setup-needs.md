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
  GitHub Apps and the merge queue (which the factory does not use, and nothing
  checks that it is off). A third table has the control panel. A short answer comes first.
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

**The design is not a source.** Each cell names a documentation page with
its date, or starts with "Not verified". After those words a cell can say
what the factory uses, with a link to the section of the design.

**Tests.** `tests/unit/PlanTable.Tests.ps1` (new, 28 tests) reads the keys,
the roles and the field `needs` from the catalogue. It failed first, because
the page was not there. `ProductNames.Tests.ps1` now reads `docs/plans.md`
too. No test can check that a page says what a cell says.

**The independent review (FIX FIRST), and what changed.**

1. The page said that the factory keeps the merge queue off. Nothing does.
   It now says: the factory does not use it, keep it off, and nothing checks
   this yet. SF-OUTSIDE-MERGE-CHECK-1 changes the row when it builds the
   check.
2. The first version let the design be the source of a "None" cell. The
   item does not allow that. The 57 such cells now start with "Not
   verified", and the test has no exception.
3. The short answer for a private target left out the start of the Copilot
   cloud agent and the keys of the GitHub Apps. It names them now.
4. "Not verified" anywhere in a cell excused a claim with no source. The
   cell must now start with those words. Each row of the two small tables is
   held by the test.
5. The Claude cells left out the third-party providers. Each cell whose page
   names them has them now.

**The re-check of the review found one more.** Four private-target cells (the
decider workflow with each model, the Copilot cloud agent, and the
environment secret) gave the paid plans the date 2026-12-15. That read
records only that GitHub Free is not enough. The paid plans come from the read of the
same page on 2026-11-29 (`docs/reviews/2026-11-29-architecture-review.md`).
Each fact now has its own link and date. All four use an environment secret,
so one record holds for all four. The short answer now says "with no PC" for
the start of the Copilot cloud agent. No test can know which read said what,
so the test is not changed: it checks that each link has a date.

The review-traps skill has two new entries: a rule told as a thing the
factory does, and a sourcing rule that a builder loosens in its own test.

**Mutation checks: 29 applied, 29 caught** (run again after the
review).

- The page: a row removed, a row doubled, an unknown choice, a wrong role,
  a wrong Claude cell, two wrong GitHub Copilot cells, a date removed, a
  source removed, a link to a heading that is not there, a design-only
  "None" cell, a claim that ends with "not verified", and each of these rows
  removed: merge queue, Actions minutes, GitHub App, Claude artifact. Also
  the merge queue row with its old words.
- The catalogue: an entry with a new key.
- The pointers: each of the four removed.
- The cell check: no read date, no real date, a future date, any website,
  the design as a source, an empty cell, "not verified" at any place.

**Left out.** SF-PLAN-TABLE-GITHUB-1: the GitHub cells that say "Not
verified".
