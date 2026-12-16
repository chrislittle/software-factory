# SF-READY-MERGE-BYPASS-1: the settings file names the merge identity, and only that identity may bypass the branch rules

**OPEN.** Filed 2026-11-30 by SF-READY-BYPASS-1. Kind: code.

> **Open board** | Stage 1: pieces | 103 | **SF-READY-MERGE-BYPASS-1** | **The readiness check finds the merge GitHub App by its ruleset bypass alone: the settings file does not name the App yet, so the owner checks its id** |

## What it is

SF-READY-BYPASS-1 makes the readiness check and the bootstrap read who may
bypass the branch rules of main. The factory has no merge identity yet
(design section 5, One identity for each role; SF-ACTIONS-HOST-MERGE-1), so
every bypass is Missing. Review finding SR-02 asks that only the merge
identity may bypass.

What happens now (since SF-MERGE-IDENTITY-BYPASS-1): the readiness check
takes the one GitHub App that bypasses every branch ruleset for pull
requests only as the merge identity, and names its id. The owner has no
way to tell the factory which App is the factory's own, so the check cannot
compare the id.

The change: a field of the per-target settings file names the merge
identity (a schema change, with its entry in `docs/schema-changes.md`). The
readiness check then accepts a bypass by that identity alone, and names
every other one.

## What it must prove

- A Pester case: a ruleset bypass actor of type `Integration` whose id the
  settings file names is Passed; any other actor, and the classic
  `enforce_admins` false, stay Missing.
- A settings file that names no merge identity keeps the line Merge
  identity as today: it names the App it finds, and the owner checks it.
  Every other bypass stays Missing.
- A mutation for the new rule, caught.

## Added 2026-12-05 (SF-MERGE-IDENTITY-BYPASS-1)

The readiness check now has a line Merge identity. It is Passed when a rule
of type `update` applies to main, and the one bypass actor of every active
branch ruleset is one GitHub App in bypass mode `pull_request`. The line
names the App's id, and the owner checks it. The branch protection line no
longer counts that App's bypass (design section 13). What is left here: a
field of the settings file names the merge GitHub App, and both lines
compare the App they find with it. Keep the settings schema version of the
other open branches in mind.
