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
- The reads of `CI result` work with the chosen token, or they move to a
  read that does (design section 5, The worker's token on the PC).

## Progress (2026-12-11)

- The way is chosen, with the owner's go-ahead: `gh` on the PC is signed
  in with a fine-grained personal access token with no Administration,
  Environments, Secrets or Variables permission. Design section 5, The
  worker's token on the PC, has the permissions, the sources and the probe.
- Measured: `gh` on the PC uses an OAuth token in the Windows keyring with
  the scopes `repo`, `workflow`, `gist` and `read:org`.
- Found: GitHub lists the Checks API as a thing that a fine-grained token
  cannot call. The factory reads `CI result` through check runs. The probe
  measures that read before the PC changes its token.
- Left: a worker runs as the owner's Windows account and can reach what
  that account reaches. Filed as SF-WORKER-OS-ACCOUNT-1.
- The owner made the token and signed `gh` in with it (owner action 15).
- The probe ran (design section 5, Measured): every admin call is refused
  by the token, with Administration, write named; every worker call works.
  The read of the Actions settings tells the two tokens apart.
- Found: `CI result` through check runs is refused. Filed as
  SF-CI-RESULT-READ-1.
- Found: the sign-in of `gh` is for the whole PC. Every Claude Code
  session of the owner used the limited token too, and work in other
  repositories was refused. So after the probe the owner signed in again
  with the full account and deleted the token. The switch waits for
  SF-CI-RESULT-READ-1, and the owner is told first that it changes every
  session on the PC.
- Left for this item: the readiness check line with its test and mutation
  check, the words that send the owner to action 14, and the change of a
  ruleset on a public repository.

## Progress (2026-12-14)

Built in the branch `feat/sf-worker-admin-token-1-readiness`:

- The readiness line Worker admin rights (design section 13, The readiness
  check; section 5, The worker's token on the PC, Built). It reads
  `GET repos/<o>/<r>/actions/permissions` with the account that `gh` uses.
  Passed for HTTP 403 with the message "Resource not accessible by personal
  access token"; Missing for HTTP 200 with the Actions settings; Not known
  for every other answer (another 403 message, a 404, an error, no answer,
  a 200 with no settings object, a read that threw). It never reads the
  repository's `permissions.admin`, which says true for the fine-grained
  token too. The read is `Get-SfWorkerAdminState` in the boundary file
  `FactoryReadyGitHub.ps1`; the meaning and the line are pure, in
  `Private/bootstrap/WorkerAdmin.ps1`.
- The Passed words of the Merge identity line say that a PC worker has
  admin rights, or that the factory does not know, while the line Worker
  admin rights is not Passed. The line stays Passed.
- Every step that sends the owner to action 14 says that it waits: the
  bootstrap's Your actions step for the merge GitHub App, the Missing line
  of the merge identity for no rule, design section 13, the agent guide,
  the user guide and action 14 itself.
- Tests: `tests/unit/WorkerAdmin.Tests.ps1` (new: the meaning of each
  answer, the line, the boundary read through a fake `gh`), and new cases
  in `FactoryReady.Tests.ps1` and `Bootstrap.Tests.ps1`.
- Mutation checks: 18 applied, 18 caught. In WorkerAdmin.ps1: a 200 read
  as no-admin; a 200 with no settings object read as admin; any 403 read
  as no-admin; the message compared without case; no answer read as an
  HTTP answer; the default line, the not-known line and the admin line
  each said Passed; the line's switch without case. In the boundary: the
  read of another path. In Test-SfFactoryReady: a read that threw read as
  no-admin; no admin state passed on. In FactoryReady.ps1: no Passed words
  for admin, none for not known, the no-admin check inverted, the wait
  sentence of action 14 removed, the line Worker admin rights removed. In
  BootstrapPlan.ps1: the wait line of the merge GitHub App step removed.

Not done in this branch, and left for this item:

- The switch of `gh` on the PC to the fine-grained token. It waits for
  SF-CI-RESULT-READ-SANDBOX-1, and the owner is told first that the sign-in
  is for every session on the PC. No build session switches it.
- The sandbox probe with that token after the switch: the readiness line
  Worker admin rights says Passed on a sandbox, measured.
- The change of a ruleset and of an environment's branch rule with that
  token on a public repository (both sandboxes are private on GitHub Free).
