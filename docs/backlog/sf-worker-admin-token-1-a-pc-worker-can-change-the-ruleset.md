# SF-WORKER-ADMIN-TOKEN-1: a PC worker runs gh with the owner's admin rights, so it can read the merge key and change the ruleset that limits who can merge

**OPEN.** Filed 2026-12-05 by SF-MERGE-IDENTITY-BYPASS-1. Kind: design, owner action and probe.

> **Open board** | Open work | 120 | **SF-WORKER-ADMIN-TOKEN-1** | **A PC worker can take the merge GitHub App's key and change the merge rulesets, because gh on the PC has the owner's admin rights: this comes before the owner makes that App** |

## What it is

Design section 5, The merge identity, makes the merge GitHub App the one
bypass actor of a ruleset on the default branch, and keeps the App's key in
the environment secret `FACTORY_MERGE_KEY` of the environment
`factory-merge`. A PC worker runs `gh` as the owner, and the owner is an
admin of the target. With those rights a worker can:

- change the deployment branch rule of `factory-merge`, or let admins
  bypass it, then read `FACTORY_MERGE_KEY` in a workflow run of its own
  branch, and put the setting back. The key stays valid, and the readiness
  check still says Passed;
- change or delete the ruleset, and then merge past the guard. The ruleset
  writes need the permission Administration, write (GitHub, Permissions
  required for GitHub Apps, read 2026-12-05). The readiness check sees this
  on its next run, but it does not stop it.

So while any worker holds admin rights on the target, the merge GitHub App
and its key protect nothing. **This item comes first:** docs/owner-actions.md,
action 14 (make the App and its key) waits until this item is done. If a
worker held admin rights at any time while the key existed, the owner makes
a new key and deletes the old one.

A cloud worker that writes through the Claude GitHub App gets
Administration, read only (Claude Code GitHub Actions, read 2026-12-05), so
it cannot change a ruleset or an environment. That is not measured.

Ways to look at, to choose from a probe:

- the owner signs `gh` in on the PC with a fine-grained personal access
  token that has no Administration permission, and makes rule changes in
  the browser. A worker on the same PC can still read that token, but it
  has no admin rights;
- a builder GitHub App for the PC workers, with no Administration
  permission (with SF-BUILDER-SOURCE-1);
- the coordinator reads the rulesets in each run, and stops merging when
  the merge identity line is not Passed. This alone does not close the
  read of the key.

## What it must prove

- `docs/design.md` section 5, The merge identity, says which way the factory
  takes, with a source for each GitHub fact.
- A sandbox probe: with the chosen way, a worker's `gh` calls that change
  the ruleset, change the environment `factory-merge`, or change its
  admin bypass are refused, measured.
- The readiness check or the install says when a worker's account has admin
  rights on the target, with a Pester test and a mutation check. The Passed
  words of the Merge identity line say it too, while any worker has admin
  rights.
- Every step that sends the owner to action 14 says that it waits for this
  item: the bootstrap's Your actions step for the merge GitHub App
  (`BootstrapPlan.ps1`, the words it prints) and design section 13. Found by
  the review of SF-MERGE-IDENTITY-BYPASS-1 on 2026-12-05.
