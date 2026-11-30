# SF-READY-BYPASS-1: the readiness check reads who may bypass the branch rules of main

**DONE 2026-11-30.** PR: feat/sf-ready-bypass-1. Filed 2026-11-30 by SF-READY-PROOF-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-READY-BYPASS-1** | 2026-11-30. **The readiness check and the bootstrap say Missing when an admin, a user, a team or a GitHub App can bypass the branch rules of main, and name a CI result check that names no GitHub App** |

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

## Done (2026-11-30)

**What changed.**

- **The design first.** `docs/design.md` section 13 has a new paragraph,
  "Who may bypass the rules": a need counts from a read only when no account
  can bypass that read's rule for that need. The factory has no merge
  identity yet, so every bypass is Missing (SF-READY-MERGE-BYPASS-1 lets the
  settings file name it later). The readiness check paragraph says so too.
- **The classic rule** (`BranchProtection.ps1`, `Get-SfClassicBypass`).
  `enforce_admins.enabled` false lets admins bypass all three needs; with no
  boolean `enabled` it is Not known. Each user, team or GitHub App in
  `required_pull_request_reviews.bypass_pull_request_allowances` bypasses the
  pull request need only; an allowances field that is not an object or a
  list is Not known.
- **The rulesets** (`ConvertTo-SfRulesetBypass`). Each actor in
  `bypass_actors` of an `active` ruleset whose target is `branch` bypasses
  all three needs, and the line names it by its type and id. A disabled
  ruleset, one in evaluate mode, and a tag or push ruleset do not count. An
  active ruleset with no `bypass_actors` (not a required field of the
  answer), a ruleset that is not an object or has no enforcement, an actor
  with no type, and a failed read are Not known. A ruleset name goes into the
  owner's line with control characters made into spaces.
- **The join** (`Join-SfBranchProtectionState`). Each read carries Bypass;
  a read with none is Not known, never nobody. A need from a bypassed read
  does not count; when no read holds it, the need is named through its
  bypass, not as a missing rule. A full rule with no bypass in the other read
  still makes it protected. The answer has two new lists: Bypass and Notes.
- **CI result with no GitHub App** is not Missing. A classic check with
  `app_id` null or -1, `CI result` only in `contexts`, or a ruleset check
  with no `integration_id`, gives a note: "No rule names the GitHub App that
  must report the status check CI result, so any GitHub App can report it."
  Only a rule that holds (not bypassed) can name the app.
- **The read** (`FactoryReadyGitHub.ps1`). A new `Read-SfGhAllPages` reads
  every page (per_page 100, at most 10 pages; ten full pages are Not known);
  the rules read now uses it too. The rulesets read
  (`GET repos/<o>/<r>/rulesets`, `includes_parents=true`, `targets=branch`)
  runs only when a ruleset rule applies to the branch. All calls stay in
  `Private/external/`.
- **The words.** The bootstrap's Your actions line and the readiness check
  name each bypass, then: "The factory has no merge identity yet, so no
  account may bypass the rules. Remove each bypass from the rules of main."
  A protected line adds the note.
- **Sources.** GitHub REST "Get branch protection" and "Get all repository
  rulesets" / "Get a repository ruleset" (docs.github.com/en/rest/branches/branch-protection,
  docs.github.com/en/rest/repos/rules), read 2026-11-30. No sandbox answer
  with a bypass is recorded (SF-READY-RULES-PROBE-1, SF-READY-BYPASS-SCOPE-1).

**Tests.** `tests/unit/BranchRules.Tests.ps1`: 43 new cases (the classic
bypass, the ruleset bypass and each actor type, the join across the two
reads, the CI result app note, the paged rulesets read with per_page 100,
page 1, `includes_parents` and `targets`, a second page, ten full pages, a
failed read, no read when no ruleset rule applies, and the owner's words).
New fixtures in `tests/fixtures/branch-protection/`:
`classic-admins-not-enforced`, `rulesets-no-bypass`, `rulesets-bypass-actors`,
`rulesets-no-bypass-field`. `tests/unit/FactoryReady.Tests.ps1`: two cases
(Missing for a bypass, Passed with the note). Rewritten to the new rule, each
with a comment: one BranchRules case whose fixture lets admins bypass, and
three InstallNovice cases (a classic answer with no `enforce_admins`, the
hand-built join, the rulesets read in the boundary case).

**Mutation checks: 27 applied, 27 caught.** M1 enforce_admins false
ignored; M2 enforce_admins unread read as nobody; M3 the pull request bypass
list ignored; M4 that bypass widened to all needs; M5 an allowances field
that is not an object read as nobody; M6 the enforcement filter removed; M7
the target filter removed; M8 no `bypass_actors` read as nobody; M9 a failed
rulesets read read as nobody; M10 a read with no Bypass read as nobody; M11
a bypassed need counted; M12 an unknown bypass counted; M13 protected
ignores the bypass; M14 incomplete ignores the bypass; M15 the CI result app
note never written; M16 the app taken from a bypassed read; M17 app id -1
counted as an app; M18 a ruleset check with no `integration_id` counted;
M19 the bypass reason dropped; M20 the rulesets read with no ruleset rule;
M21 the read stops after page 1; M22 ten full pages read as complete; M23
`includes_parents` not sent; M24 `targets` not sent; M25 the ten pages
reason dropped; M26 the owner's line leaves out the bypass; M27 the owner's
line leaves out the note.

**Found on the way, each its own item.**

- SF-READY-MERGE-BYPASS-1: the settings file names the merge identity, and
  only that identity may bypass.
- SF-READY-BYPASS-SCOPE-1: the rulesets read does not check which branches
  a ruleset targets, so a bypass in a ruleset for another branch says
  Missing; and whether "Get all repository rulesets" gives `bypass_actors` to
  the owner's account is not measured.

**Review round 1 (independent review).**

- MUST FIX, fixed: a `users`, `teams` or `apps` list in the classic pull
  request bypass list that is not a list had no test, so the mutation
  `{ $reasons.Add($allowUnread); continue }` to `{ continue }` survived. A
  new case covers each of the three keys and expects Not known. The mutation
  now fails 3 tests (M28, caught).
- NOTE, fixed: the owner's sentence named the JSON key `enforce_admins`. It
  now uses the setting's name on GitHub: "The classic branch rule does not
  apply to admins, because its setting "Do not allow bypassing the above
  settings" is off." Source: GitHub Docs "About protected branches" and
  "Managing a branch protection rule", read 2026-11-30. A mutation back to
  the old sentence fails 3 tests (M29, caught).
- NOTE, filed: SF-READY-BYPASS-SCOPE-1 now also holds three readings that
  stay on the safe side: `bypass_mode` `pull_request` is read as `always`;
  a bypass in one ruleset marks the needs another ruleset gives; and
  `current_user_can_bypass` is not read. Its What it must prove asks for a
  decision and a test for each, and for the recorded answer of whether the
  list gives `bypass_actors`.

Mutation checks in all: 29 applied, 29 caught.
