# SF-READY-BYPASS-1: the readiness check reads who may bypass the branch rules of main

**OPEN.** Filed 2026-11-30 by SF-READY-PROOF-1. Kind: code.

> **Open board** | Stage 1: pieces | 96 | **SF-READY-BYPASS-1** | **The readiness check says Passed for branch rules that an admin or any bypass actor can skip** |

## What it is

SF-READY-PROOF-1 makes branch protection Passed only when the rules of main
require a pull request and the status check `CI result`, and block force
pushes. It does not read who may skip those rules:

- the classic rule's `enforce_admins.enabled` (false lets an admin, such as
  the owner's account that every worker uses, merge past the rule);
- the bypass actors of each ruleset (the rules endpoint does not list them;
  the ruleset itself does);
- the GitHub App that must report `CI result` (`app_id` in the classic
  `checks`, `integration_id` in a ruleset rule). Any app can report a check
  of that name when neither is set.

What happens now: the readiness check can say Passed while the account that
every worker uses can still merge past the rules. The review finding SR-02
asks that only the merge identity may bypass. That identity does not exist
yet (SF-ACTIONS-HOST-MERGE-1 and the factory's GitHub App).

## What it must prove

- Pester cases with answers shaped from GitHub's REST pages (cited with the
  date read): `enforce_admins` false is Missing; a ruleset with a bypass
  actor that is not the merge identity is Missing; a `CI result` check with no
  app is named.
- The ruleset read follows its pages, as the rules read does.
- A mutation for each new rule, each caught.
