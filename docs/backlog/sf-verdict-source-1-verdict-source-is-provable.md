# SF-VERDICT-SOURCE-1: a verdict posted by a routine cannot yet be told apart from the owner's own comment

**DONE 2026-11-29.** PR: feat/sf-verdict-source-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-VERDICT-SOURCE-1** | 2026-11-29. **The design gives each role its own identity; when the factory merges by itself, the guard refuses a verdict from a builder's or the coordinator's account** |

## What it is

The guard (SF-GUARD-1) accepts a review, a security pass or a layer-2 scan
record only when its source kind and its GitHub account match an entry of
`trustedSources` in the merge proof, and its commit is the head commit.

A security pass on another branch measured that routine comments are posted
as the owner's GitHub user, not as a bot. So the account cannot tell the
factory's reviewer from the owner, or from any routine of the owner. The kind
in the proof is only as good as the writer that sets it, and nothing yet sets
it from a fact that a person cannot type.

Find a source that only the reviewer can produce, and make the merge proof
writer (SF-MERGE-PROOF-1) read the kind from it. Options to weigh: a check run
or a commit status that only the factory's GitHub App can write; a record
signed with a key in Key Vault; a reviewer that runs under its own GitHub App
identity. Change `docs/design.md` first.

**The bootstrap writes these sources by default (SF-INSTALL-NOVICE-1).** With
`-Tools claude` or `both`, the bootstrap writes the owner's login with
`performedViaGitHubApp` claude as the coordinator, reviewer and security
reviewer sources (`Get-SfDefaultTrustedSource`). When this item changes the
source of a record, change those bootstrap defaults in the same pull request.
## What it must prove

- A record comment edited after it was written (an old FIX FIRST edited to
  SHIP) does not reach the guard as a record of the head commit. Today the
  merge proof gives Not known for any edited record (SF-MERGE-PROOF-1); the
  chosen source must keep that, or prove the edit cannot happen.
- A comment that says "Verdict: SHIP" for the head commit, written by the
  owner's account outside the reviewer, does not reach the guard as a
  `reviewer` record; a test of the merge proof writer shows it.
- In the sandbox: the reviewer's verdict and an owner comment with the same
  words are both on one pull request, and only the reviewer's counts.
- The security-review skill's "forged signal" check passes on the chosen
  source.

## Done (2026-11-29)

**What changed.** The owner asked for one model for every role: the
builder, the reviewer, the security reviewer, the coordinator and the
merger. Design section 5 has a new part, One identity for each role:

- The rule: each role that the guard trusts has an identity no other role
  can use. The owner's login is the builder's login, because a PC builder
  runs `gh` as the owner. `github-actions[bot]` is a builder's login too,
  because a builder can push a workflow. One GitHub App gives one identity
  for all its uses (Claude GitHub App documentation, read 2026-11-29).
- A table of each role: its identity today, what proves it on GitHub, its
  identity in the plan, and the owner's setup.
- The five options for the reviewer's identity, each with GitHub's or
  Claude's documentation read 2026-11-29 or marked not verified: (a) a
  reviewer GitHub App, (b) GitHub's review objects, (c) Copilot code review,
  (d) `github-actions[bot]`, (e) the shared identity on a commit. Claude Code
  Review is noted.
- The recommendation: (a) for an owner with Claude, (c) after the bake-off
  for an owner with only Copilot. The choice is the owner's
  (docs/owner-actions.md, action 11, click by click); section 12 has the row.
- Decided 2026-11-29 (the owner can reverse it), and built: when
  `factoryMergesByItself` is true, the guard refuses a review, security pass
  or layer-2 scan record whose login is an owner, `github-actions[bot]` or a
  coordinator source's login, in any case (`Get-SfOtherRoleLogin`,
  `Get-SfRecordFinding -OtherRoleLogins`). While the owner presses merge,
  the guard allows what it allowed before. No schema changed.
- The bootstrap (as changed in review round 1, below) keeps its four
  default sources. Your actions says when a reviewer source uses an account
  that builders use, and asks for one reviewer GitHub App for both reviewer
  kinds before the factory merges by itself. Design section 13 says so.

**Tests.** Guard.Tests.ps1: a new Describe with 18 cases. Distinct
identities of each kind allow when the factory merges by itself; the
reviewer and the security reviewer may share one App; the sample allows
while the owner presses merge, and refuses review and security pass when
the factory merges by itself; ten refusals, one each for an owner through
`claude`, an owner with no App, a second owner, an owner in another case,
`github-actions[bot]`, a coordinator login, a coordinator login through
another App, a security pass from an owner and from `github-actions[bot]`,
and a layer-2 record from an owner; the trust check comes first; the list
of other-role logins. MergeProof.Tests.ps1: with a reviewer App as the
reviewer source, a SHIP from the owner's login is not read; only the App's
verdict is. InstallNovice.Tests.ps1 and ActionsBootstrap.Tests.ps1: the
Your actions lines (round 1 below).

**Mutation checks: 15 applied, 15 caught.**

- M1 the shared check removed; M2 the compare made case-sensitive; M3 the
  rule always on; M4 the rule never on; M5, M6, M7 the logins not given to
  the review, the security pass, the layer-2 record; M8 owners left out;
  M9 `github-actions[bot]` left out; M10 coordinator logins left out; M11 the
  wrong source kind read as the coordinator: each caught by Guard.Tests.ps1.
- M12 to M15 checked the first bootstrap change (no reviewer defaults),
  which review round 1 reversed; round 1 has its own mutations below.

**Review round 1 (FIX FIRST on 47bab1d), and what was done:**

- Must fix 1 (High): with the reviewer defaults removed, a new target's
  merge command refused every job, while the owner text said nothing
  changes while the owner presses merge. Fixed: `Get-SfDefaultTrustedSource`
  writes the owner's login through `claude` for the reviewer and the
  security reviewer again. The bootstrap writes `factoryMergesByItself`
  false, so these count while the owner presses merge. A new Your actions
  line says the reviewers post as an account that builders also use, and
  asks for one reviewer GitHub App before the factory merges by itself (it
  says the guard refuses them when the file already merges by itself).
  Design sections 5 and 13 and owner action 11 say so. Tests: a fresh
  `-Tools claude` settings file with a routine SHIP gives an allow while the
  owner presses merge, and a refusal when the factory merges by itself; the
  four defaults; the line in both forms; no line for an App source.
- Must fix 2: the line for a file with no reviewer source names the
  reviewer and the security reviewer and one GitHub App for both; owner
  action 11 says the build session writes the App as both sources. Test in
  ActionsBootstrap.Tests.ps1.
- Note, layering: `Get-SfActionsHostLogin` and `Get-SfActionsHostApp` moved
  from the bootstrap to `Private/settings/Get-SfActionsHostIdentity.ps1`.
- Note, sibling place: the merge command's finish of a pull request merged
  by another hand passes `-OtherRoleLogins` when the factory merges by
  itself. Test in MergeCommand.Tests.ps1.
- Note, owner steps: GitHub's pages were read again today and cited at
  each group of steps: the 34-character name limit (quoted), the key pages
  (Edit, Credentials, Key pairs, New key), and the install page. Where
  GitHub shows the App ID is not in the page: the step says not verified.
- Note, design: the identity sentence now rests on "attributed to the app"
  (GitHub) and on the Claude page that all Claude features share one App;
  the quote about one permission set is not used for identity. The Copilot
  cloud agent and Copilot code review login question is in
  SF-COPILOT-REVIEW-SOURCE-1 and design option (c).
- Round 1 mutations: 8 applied, 8 caught. R1 the reviewer defaults removed
  (InstallNovice); R2 the shared-account line never written (InstallNovice,
  ActionsBootstrap); R3 the line for any reviewer source, shared or not
  (InstallNovice); R4 the "merges by itself" form never chosen
  (InstallNovice); R5 the security reviewer left out of the no-source line,
  R6 the one-App sentence removed (ActionsBootstrap); R7 the merge command
  finish path without the rule, R8 with the rule always on (MergeCommand).

**What it must prove, item by item.** The edited-record rule of
SF-MERGE-PROOF-1 is unchanged. The merge proof test shows that an owner
SHIP does not reach the guard once the reviewer is its own App. The sandbox
run with both comments needs the owner's App: SF-REVIEWER-APP-1.

**Filed for what is left:**

- SF-REVIEWER-APP-1: the reviewer posts as the owner's reviewer GitHub App;
  the sandbox probes of its login and of the environment secret.
- SF-SECURITY-REVIEWER-APP-1: a reviewer that shares the App can write a
  security pass.
- SF-COPILOT-REVIEW-SOURCE-1: Copilot code review reads its instructions
  from the job branch.
- The coordinator's and the merger's identities stay with
  SF-COORDINATOR-IDENTITY-1, SF-COORDINATOR-SOURCE-1,
  SF-ACTIONS-HOST-IDENTITY-1 and SF-ACTIONS-HOST-MERGE-1; the builder's
  source kind with SF-BUILDER-SOURCE-1.

**Security.** The branch changes a refusal of the guard. The security pass
runs, and the owner runs a Claude Security branch scan on
`feat/sf-verdict-source-1`.