# SF-READY-BYPASS-SCOPE-1: the bypass read counts the rulesets of other branches, and its answer is not measured

**OPEN.** Filed 2026-11-30 by SF-READY-BYPASS-1. Kind: code.

> **Open board** | Stage 1: pieces | 100 | **SF-READY-BYPASS-SCOPE-1** | **The readiness check says Missing for a bypass in a ruleset that does not apply to main** |

## What it is

SF-READY-BYPASS-1 reads who may bypass the ruleset rules of main from every
page of `GET repos/<o>/<r>/rulesets` (`includes_parents=true`,
`targets=branch`). Each `active` ruleset counts. The read does not check
which branches each ruleset targets (its `conditions`), so a ruleset for
another branch counts too.

What happens now: a target with a ruleset for a release branch that an
account can bypass gets "Branch protection: Missing", and the line names
that bypass, though the rules of main hold. The answer is never Passed by
mistake: the defect is a Missing that is not true.

Two ways to fix it, to choose from a sandbox answer:

- read `ruleset_id` from each rule of "Get rules for a branch", and count
  only those rulesets. The page "Get rules for a branch" (read 2026-11-30)
  does not list that field, so it is not verified;
- read `conditions.ref_name` (`include`, `exclude`, `~DEFAULT_BRANCH`,
  `~ALL`, patterns) of each ruleset, as the page "Get all repository
  rulesets" lists it.

Also not measured: whether "Get all repository rulesets" gives
`bypass_actors` to the owner's account. That page lists the field with no
note on who sees it; the page "Get a repository ruleset" says that field
comes only to an account with write access to the ruleset. The reader reads
an active ruleset with no `bypass_actors` as Not known.

## What it must prove

- A sandbox answer of "Get rules for a branch" and of "Get all repository
  rulesets", recorded in `tests/fixtures/branch-protection/` (with
  SF-READY-RULES-PROBE-1), for a public sandbox with two rulesets: one for
  main and one for another branch with a bypass actor.
- A Pester case from that answer: the bypass of the other branch's ruleset
  is not named, and main's rules are Passed.
- A mutation for the new rule, caught.
