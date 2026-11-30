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
- The bootstrap writes no reviewer and no security reviewer source. It
  writes the coordinator (when the GitHub Actions coordinator is off) and
  the layer-2 scan record. Your actions asks for a reviewer GitHub App and
  says not to use the owner's own login. Design section 13 says so.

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
four-source tests are rewritten on purpose to two sources, with the new
Your actions lines.

**Mutation checks: 15 applied, 15 caught.**

- M1 the shared check removed; M2 the compare made case-sensitive; M3 the
  rule always on; M4 the rule never on; M5, M6, M7 the logins not given to
  the review, the security pass, the layer-2 record; M8 owners left out;
  M9 `github-actions[bot]` left out; M10 coordinator logins left out; M11 the
  wrong source kind read as the coordinator: each caught by Guard.Tests.ps1.
- M12 the bootstrap writes a reviewer source again (InstallNovice,
  ActionsBootstrap); M13 the "Do not use your own login" sentence removed
  (InstallNovice); M14 the layer-2 sentence removed (InstallNovice,
  ActionsBootstrap); M15 the Claude coordinator written beside the GitHub
  Actions one (ActionsBootstrap).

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