# SF-DECIDER-SOURCE-1: the decider has no identity of its own, so a target cannot trust any decider answer

**OPEN.** Filed 2026-12-14 by SF-DECIDER-1. Kind: design, code and owner setup.

> **Open board** | Stage 1: pieces | 10 | **SF-DECIDER-SOURCE-1** | **No sandbox run yet: an answer from the decider GitHub App counts, and the same answer from the owner's account does not** |

## What is wrong

Since SF-DECIDER-1, the coordinator counts a decider answer only from a
trusted source of the kind `decider` whose login no other role can post as
(design section 6). A cloud scheduled task posts as the owner's login with
the GitHub App `claude` (measured, design section 5), and a builder posts
the same way. So a decider in a cloud scheduled task cannot be a trusted
decider source: every answer of it is Not known, and the job waits for the
owner.

The bootstrap writes no decider source (design section 13), and Your
actions says nothing about one.

**The guard does not refuse the decider's login (found in the review of
SF-DECIDER-1).** The decider side refuses a decider source whose login
another role uses (`Get-SfDeciderRefusedLogin`). The guard side does not do
the same: `Get-SfOtherRoleLogin` lists the owners, `github-actions[bot]`
and the coordinator sources, but no decider source. So a reviewer source
that shares the login of the decider source still counts for the guard,
and a decider answer could stand beside a verdict from the same account.

## What it must prove

- Design section 5 first (One identity for each role): the decider's
  identity, for example a decider GitHub App of the owner, and how the
  decider gets its token without a key in a prompt (CLAUDE.md, never handle
  a private key).
- Owner setup in docs/owner-actions.md, click by click, with GitHub's pages
  cited with the date read.
- Your actions says when the settings file has no decider source, and when
  its decider source uses a login that another role uses, in plain words.
- The guard refuses a reviewer, security reviewer, layer-2 scan or test
  record source whose login is the login of a decider source
  (`Get-SfOtherRoleLogin` lists the decider logins), with a test and a
  mutation check for each refusal (hard rule 12).
- In the sandbox: an answer comment from the decider identity counts, and
  the same comment from the owner's account does not.

Left after the progress of 2026-12-14 (below): the sandbox run only. It
stays in this item, and SF-DECIDER-SANDBOX-1 uses it. It needs the owner's
decider GitHub App (docs/owner-actions.md, action 16, parts 1 to 3) and the
decider workflow (SF-DECIDER-WORKFLOW-1, built on 2026-12-28). The run
measures:

- the login `<decider-app-slug>[bot]` and the GitHub App
  `<decider-app-slug>` of a comment made with the App's installation token;
- that the coordinator reads an answer comment from that source as an
  answer (`Get-SfJobFactsAnswer`), and the same comment from the owner's
  account as nothing;
- that a run of the decider workflow on a job branch does not get
  `FACTORY_DECIDER_KEY` (the branch rule of the environment
  `factory-decider`). For this, push a copy of the workflow with no `if:`
  to a branch of the sandbox, and start it on that branch with the owner's
  yes. GitHub must refuse the two jobs before their first step;
- that a re-run of an old run, after main moved, ends at the step Refuse a run
  that is not on the head of the default branch, and makes no token;
- the date, the issue numbers and the spend.

## Progress (2026-12-14)

Built in the branch `feat/sf-decider-source-1`:

- **Design first.** Design section 5 has a new part, The decider's
  identity: the decider GitHub App of the owner (Contents, read; Issues,
  read and write; Metadata, read; no webhook; on the target only), and its
  key in the environment secret `FACTORY_DECIDER_KEY` of the environment
  `factory-decider`. The decider workflow on the default branch makes the
  token and gives it to the Claude Code GitHub Action in `github_token`.
  The model never gets the key. Each fact cites its page, read 2026-12-14,
  or says not verified. The table of One identity for each role, section
  6 and section 13 changed with it.
- **Owner setup.** docs/owner-actions.md, action 16: part 1 (make the App,
  install it) now; part 2 (the key and the environment) waits for a public
  target or GitHub Pro, and for SF-WORKER-ADMIN-TOKEN-1. Nothing is marked
  as done by the owner.
- **Your actions.** The bootstrap says when the settings file has no
  decider source, and when a decider source posts as an account that
  another role uses. The readiness check has a new line, Decider identity,
  with the reader's own rule (`Get-SfDeciderRefusedLogin`). The agent guide
  and the user guide name it.
- **The guard.** `Get-SfOtherRoleLogin` lists the login of each decider
  source. So, when the factory merges by itself, the guard refuses a
  review, a security pass, a layer-2 scan record or a test record whose
  login is a decider's login (also in another case, through another GitHub
  App, or of a second decider source). The reason now says "an account that
  a builder, the coordinator or the decider can also use". The merge
  command's line about a shared account, the readiness line Reviewer
  identity and the bootstrap's lines say the same. `Get-SfDeciderRefusedLogin`
  takes the decider sources out before it asks that list, so no decider is
  refused for its own login.
- Tests: Guard.Tests.ps1 (a review, a security pass, a layer-2 scan
  record and a test record from a decider's login are refused when the
  factory merges by itself, and allowed while the owner presses merge; the
  list of other roles in order, once each); DeciderAnswer.Tests.ps1 (two
  decider sources: neither is refused for its own login);
  FactoryReady.Tests.ps1 (the line Decider identity: Passed, Missing with no
  source, Missing for each shared login in any case, Not known; the line
  Reviewer identity for a reviewer on the decider's login);
  InstallNovice.Tests.ps1 (the two lines of Your actions);
  ReadmeQuickStart.Tests.ps1 (the agent guide's table has the new line).
  The old sentences in the other test files changed with the reason text.
- Mutation checks: 10 applied, 10 caught. M1 the decider out of
  `Get-SfOtherRoleLogin` (9 guard tests and 1 readiness test fail); M2 the
  decider sources left in `Get-SfDeciderRefusedLogin` (44 fail); M3 to M6
  the decider logins taken out at the review, the security pass, the
  layer-2 scan and the test record call of the guard, one at a time (4, 1,
  1 and 1 fail, each the decider case of that refusal); M7 and M8 the
  readiness line's two Missing branches; M9 and M10 the bootstrap's two
  lines. Each file was restored, and `git status` was clean after.
- Filed: SF-DECIDER-WORKFLOW-1 (no decider workflow writes the answer with
  the App's token).
- Fix round (2026-12-14, the owner's constraint on GitHub Actions minutes):
  design section 5, The decider's identity, now says where the decider
  workflow runs. A public target uses a GitHub-hosted runner. A private
  target uses the owner's builder-only pool of single-use self-hosted
  runners, never a runner of the target's CI. A run on that pool is not
  measured. SF-DECIDER-WORKFLOW-1 has the same rule in What it must prove.
  Docs only; no test held the old sentence.
- Review round 1 (2026-12-14, FIX FIRST), documents only:
  1. Design rule 3, the tables of sections 2 and 3a, section 6 and the
     stage 1 probes said the decider's place was not decided, or a cloud
     scheduled task, the Claude API or Copilot CLI. Fixed: the decider
     writes its answer only from the decider workflow with its own GitHub
     App's token, and an answer from any other place counts for nothing.
     The model that answers is a separate choice.
  2. docs/architecture.md had no Decider row in its identity table and the
     old sentence. Fixed.
  3. The design said the settings file's spend limits cover the decider's
     Claude use. Nothing enforces `claudeApiUsdPerMonth`, and
     `CLAUDE_CODE_OAUTH_TOKEN` draws on the owner's Claude plan. Fixed in
     the design, and named in SF-DECIDER-WORKFLOW-1.
  4. The cross-reference to the builder-only pool waits for the branch
     `docs/sf-builder-host-1-github-default` to merge.
  Gates: Ledger, SourceHygiene, FactoryWords, NoLiveIdentifiers,
  ProductNames and ReadmeQuickStart passed.
- Fix 4 of review round 1 (2026-12-14): main came in with SF-BUILDER-HOST-1
  (merge 3daec66). Two conflicts in docs/design.md and one in
  docs/agent-guide.md were resolved with both sides kept. The decider text
  now points to design section 7, Where builders run by default. It says
  that the builder-only pool is not the owner's PC. Section 5 and action 16
  say that the key waits for SF-WORKER-ADMIN-TOKEN-1 only while a work type
  on the PC is on, as action 14 now says. The full suite passed: 4845
  Pester tests, 0 failed, 1 skipped; the node tests passed.
