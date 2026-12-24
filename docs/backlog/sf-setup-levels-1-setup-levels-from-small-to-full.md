# SF-SETUP-LEVELS-1: the setup has levels, and level 1 needs no GitHub App because the owner merges

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 9). Kind: design and code.

> **Open board** | Open work | 20 | **SF-SETUP-LEVELS-1** | **A new team must set up every part at once: 4 to 6 GitHub Apps, 5 environments and a token that expires** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 9) found
that the setup is too heavy for a new team. The lines are of `main` at
c2fc9f2:

- Your actions has 16 to 18 lines after an install.
- The setup needs 4 to 6 GitHub Apps, 5 environments, a token that
  expires, and cloud scheduled tasks made by hand.
- Environment secrets need a public repository or a paid plan (design
  lines 1953-1955, 2284-2287).

There is one setup only. A team cannot start small and add parts later.

## What to do

- Write the setup levels in `docs/design.md`. Level 1: the owner merges
  each pull request, and the factory needs no GitHub App. Each higher level
  adds the parts it needs (reviewer App, decider App, merge App), and says
  what it adds.
- Make the install ask for a level and write only the setup of that level.
- Make Your actions show only the lines of the chosen level.
- Say the plans that each level needs, with a link to the table of plans,
  `docs/plans.md` (SF-PLAN-TABLE-1).

## What it must prove

- A unit test: a level 1 install plan has no GitHub App, no environment and
  no token in Your actions.
- A unit test: each higher level adds only its own lines.
- A sandbox run: a level 1 target moves one job to a pull request that the
  owner merges, with no GitHub App installed.
