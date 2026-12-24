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

### Review round 1 (2026-12-14)

The independent review said FIX FIRST. Each finding and what was done:

- MUST FIX: the Merge identity Missing lines for "nobody can bypass" and
  "another actor can bypass" named the merge GitHub App with no wait for
  the line Worker admin rights. Only the "no rule" line had it. Fixed:
  every Missing line of the merge identity that names the App carries the
  wait, and so does the branch protection line that names a bypass
  (`Get-SfBranchProtectionAction`, which the bootstrap and the readiness
  check both print). The pinned tests in `FactoryReady.Tests.ps1` and
  `BranchRules.Tests.ps1` hold the new words. Design section 13 says that
  each such line carries the wait.
- Note 1: the Passed words said "A PC worker uses that account". The check
  reads only the sign-in of the `gh` that ran it. Fixed: the words say
  "the account that gh used for this check", and that a worker that starts
  with another token or account is not covered.
- Note 2: the Missing words said that any 200 can change a ruleset. A 200
  proves the read (Administration, read); that a read-only token gets 200
  is not measured. Fixed: the Missing line and the merge identity words say
  that the account "can have admin rights".
- Notes 3 and 4 (a write-role account has no measured answer and no way to
  Passed; Passed does not prove no Environments, Secrets or Variables):
  filed as SF-WORKER-ADMIN-SCOPE-1.
- Mutation checks of this round: 7 applied, 7 caught (the wait removed
  from each of the three Missing lines and from the branch protection
  bypass line; the old Passed claim; "has admin rights" in the Missing
  line; the same in the merge identity words).

## Since 2026-12-14: only while a PC work type of any role is on

The owner set the goal on 2026-12-14 that no worker of any role runs on
the owner's PC by default (design rule 2; section 7, Where builders run by
default; SF-BUILDER-HOST-1). The switch of `gh` on the PC to the
fine-grained token is withdrawn as a step for every owner: a `gh` sign-in
is for the whole PC, so it changes every other project of the owner. It
stays the way while a PC work type of any role is on (design section 5,
The worker's token on the PC; docs/owner-actions.md, action 15).

- Today the catalogue sets the Claude reviewer and the Claude security
  reviewer on the PC (SF-REVIEWERS-OFF-PC-1), so this item still applies
  to every target.
- The readiness line Worker admin rights still reads every target. The
  change that makes it apply only while a PC work type of any role is on
  is SF-WORKER-ADMIN-PC-ONLY-1.
- When no PC work type of any role is on, action 14 waits for the proof of
  each builder of the target (SF-ACTION-BUILDER-SANDBOX-1 for a Claude
  builder; SF-COPILOT-RUNNER-PROBE-1 and SF-COPILOT-AGENT-1 for the
  Copilot cloud agent), not for this item.

## Found again (SR-04, 2026-12-24)

Finding SR-04 of the security review of 2026-11-30, fix 4, asks for a token
for the target only: "PC builders run with a token for the target only". The
design gives the token more: each target, the factory repository and the
sandbox repositories (design section 5, The worker's token on the PC). So a
PC worker of one target can write to the other targets and to the factory.
SF-WORKER-UNTRUSTED-TEXT-1 did not change this.

**The question for the owner:** which repositories does the token of a PC
worker name?

- One target only. A worker that obeys a stranger's text reaches one
  repository. Each target then needs its own token, and `gh` on the PC has
  one sign-in for all sessions, so the worker must get its token in another
  way. That way is not designed.
- Each target, the factory repository and the sandboxes, as the design says
  now. It is one sign-in, with the wider reach.

The question applies only while a PC work type is on. What it must prove: the
owner's answer is in design section 5, and a sandbox probe with the chosen
token shows that a write to a repository outside the answer is refused.
