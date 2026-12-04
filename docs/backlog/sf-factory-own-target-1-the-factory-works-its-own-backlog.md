# SF-FACTORY-OWN-TARGET-1: the factory's coordinator works the factory's own backlog

**OPEN.** Filed 2026-12-04 by SF-FACTORY-EVOLVE-1. Kind: owner decision, then a bootstrap and a sandbox run. Waits for cut-over (design section 10), which is the owner's decision.

> **Open board** | Open work | 86 | **SF-FACTORY-OWN-TARGET-1** | **The factory's own changes go through the three loops by hand: sessions follow AGENTS.md, and no coordinator works this backlog** |

## What it is

Design section 15, The factory's own changes go through the three loops.
Today a session builds each factory item with the agents `sf-builder`,
`sf-reviewer` and `sf-security-reviewer`, by the rules of AGENTS.md. The
factory repository has no settings file and no coordinator workflow (design
section 10). So the factory's own coordinator, guard and app do not work
this backlog.

The owner decides at cut-over if the factory repository becomes a target
of itself. If yes:

- The bootstrap goes into the factory repository, as into any target.
- Each factory item gets its version line (design section 8), so that a
  factory release has its Must items and its limits.
- AGENTS.md keeps the rules for a session that works by hand, and says
  which way an item goes.
- The outer loop of the factory gets its feedback sources in the settings
  file: an issue in the factory repository, and a refusal that a target
  shows after an update (SF-OUTER-LOOP-1).

One risk is special to this target. The factory repository is public
(design section 10), so any GitHub account can open an issue in it. Only an
issue that an owner of the settings file accepts can become a job.

A second risk: the coordinator that works the factory's backlog must run a
release, never the branch that a job changes. The pin gives this (design
section 15, The pin).

## What it must prove

- The owner's decision, written in `docs/design.md` section 12 or 15.
- The bootstrap pull request in the factory repository, and
  `Test-SfFactoryReady` with what is left.
- One factory item goes from its item file to the merge through the
  coordinator, with the guard's proof for the exact commit.
- A measurement: an issue from an account that is not an owner starts no
  worker in the factory repository.
- A measurement: the coordinator that checks a job of the factory runs the
  release of the pin, not the code of that job's branch.
