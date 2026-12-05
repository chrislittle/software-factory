# SF-WORKER-ADMIN-TOKEN-1: a PC worker runs gh with the owner's admin rights, so it can change the ruleset that limits who can merge

**OPEN.** Filed 2026-12-05 by SF-MERGE-IDENTITY-BYPASS-1. Kind: design, owner action and probe.

> **Open board** | Open work | 120 | **SF-WORKER-ADMIN-TOKEN-1** | **A PC worker can delete the merge identity ruleset before it merges, because gh on the PC has the owner's admin rights** |

## What it is

Design section 5, The merge identity, makes the merge GitHub App the one
bypass actor of a ruleset on the default branch. That stops a worker's plain
`gh pr merge`. A PC worker runs `gh` as the owner, and the owner is an admin
of the target. The ruleset writes need the permission Administration, write
(GitHub, Permissions required for GitHub Apps, read 2026-12-05). So a PC
worker can change or delete the ruleset, or the environment `factory-merge`,
first, and then merge past the guard.

A cloud worker that writes through the Claude GitHub App gets Administration,
read only (Claude Code GitHub Actions, read 2026-12-05), so it cannot change
a ruleset. That is not measured.

The readiness check says Missing on its next run after such a change. It
does not stop the change.

Ways to look at, to choose from a probe:

- the owner signs `gh` in on the PC with a fine-grained personal access
  token that has no Administration permission, and makes rule changes in
  the browser. A worker on the same PC can still read that token, but it
  has no admin rights;
- a builder GitHub App for the PC workers, with no Administration
  permission (with SF-BUILDER-SOURCE-1);
- the coordinator reads the rulesets in each run, and stops merging when
  the merge identity line is not Passed.

## What it must prove

- `docs/design.md` section 5, The merge identity, says which way the factory
  takes, with a source for each GitHub fact.
- A sandbox probe: with the chosen way, a worker's `gh` call that changes the
  ruleset is refused, measured.
- If the coordinator check is chosen: a Pester test that the coordinator
  stops merging when the merge identity is not Passed, with a mutation check.
