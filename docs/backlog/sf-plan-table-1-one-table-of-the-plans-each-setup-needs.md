# SF-PLAN-TABLE-1: one table says which GitHub, Claude and Copilot plan each part of the setup needs

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 9). Kind: docs.

> **Open board** | Open work | 22 | **SF-PLAN-TABLE-1** | **No one table says which GitHub, Claude or Copilot plan each part of the factory needs** |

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
