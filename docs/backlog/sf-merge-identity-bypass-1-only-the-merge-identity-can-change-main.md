# SF-MERGE-IDENTITY-BYPASS-1: GitHub lets any worker merge around the guard, because no rule limits who can change main

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-02, part 2). Kind: design, owner action and code.

> **Open board** | Waiting on the owner | 15 | **SF-MERGE-IDENTITY-BYPASS-1** | **Any worker can merge past the guard: the merge GitHub App design and the readiness line are built; the probe waits for SF-WORKER-ADMIN-TOKEN-1, then the owner's App and rulesets** |

## What it is

The guard is the only merge path in the factory's own code. GitHub knows
nothing of the guard. Every worker writes to GitHub with the owner's account,
and that account can merge a pull request. On the factory's own repository
the ruleset asks for a pull request and a passed `CI result`, with no
approval (`docs/owner-actions.md`, Done). So a PC builder that runs
`gh pr merge` on its own pull request merges with no guard and no review.

For a cloud worker, the only measured barrier to a direct merge call is the
cloud scheduled task's auto mode safety check (`docs/design.md` section 5,
the Merge row of the measured table). That check is a model, not a permission. Whether
the Claude cloud proxy passes the call when the check allows it is not
verified.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-02) asks for this target design:

1. The factory's merge identity (a GitHub App) is the one bypass actor of a
   ruleset on `main`. No worker holds that App's token. Then GitHub refuses
   a merge that the guard did not make.
2. Until then, `docs/design.md` and the README say in one plain sentence
   that the guard is a rule of the factory, not a rule of GitHub.

The readiness check that reads the rules themselves is SF-READY-PROOF-1.
The reviewer's own identity is SF-REVIEWER-APP-1. This item is the merge
identity and the ruleset.

## What it must prove

- The design change in `docs/design.md` first: which identity is the one
  bypass actor, who holds its token, and what each worker holds instead.
- SF-WORKER-ADMIN-TOKEN-1 is done first: no worker uses an account with
  admin rights on the target. Only then the owner does
  `docs/owner-actions.md`, action 14.
- A sandbox probe, run by the owner: a worker's token tries
  `PUT pulls/<n>/merge` and a push to `main`, and GitHub refuses both. The
  merge identity's call with the guard's allow merges. A dispatch of the
  merge workflow on a job branch, and on a tag named `main`, gets no key. A
  re-run of an old merge run, after main moved, gets no token.
- The GitHub documentation page for ruleset bypass actors, read with the
  date.
- The plain sentence in the README and `docs/design.md` until the ruleset
  is in place.

## Done so far (2026-12-05)

The item stays OPEN: the sandbox probe waits for the owner's GitHub App,
environment and rulesets (docs/owner-actions.md, action 14).

**The design** (`docs/design.md` section 5, The merge identity). The merge
identity is one GitHub App of the owner, the merge GitHub App. It is the one
bypass actor, for pull requests only, of a ruleset on the default branch
with the rule "Restrict updates". The rules that the factory needs stay in a
second ruleset with no bypass list. The key is the environment secret
`FACTORY_MERGE_KEY` of the environment `factory-merge`, limited to the
default branch. Only the merge job of the merge workflow makes a token, and
it runs the guard first. Every host asks that job with `workflow_dispatch`;
no worker and no model session holds the key or a token. (The fix round
below found that this holds only after SF-WORKER-ADMIN-TOKEN-1.) Each GitHub fact
has its page and the date read (2026-12-05) in the design. What is not
verified is said there: that "Restrict updates" also stops a merge of a
pull request, whether a bypass in one ruleset reaches the rules of another,
whether a merge that changes a workflow file needs the Workflows
permission, and whether the environment's branch rule keeps the key from a
run of a job branch.

**The sentence until the ruleset is in place.** README.md and
`docs/design.md` say: "The guard is a rule of the factory, not a rule of
GitHub." The design had "not of GitHub"; it now has the exact words.

**The code.**

- `ConvertTo-SfMergeIdentityState` (pure, `BranchProtection.ps1`) reads the
  rules of the branch and the rulesets: merge-app, no-rule, nobody, others
  or not-known. `Get-SfBranchProtectionState` gives it as `MergeIdentity`,
  from the same two reads.
- The readiness check has a tenth line, Merge identity
  (`Get-SfMergeIdentityLine`): Passed only for the one GitHub App in bypass
  mode `pull_request`, and it names the App's id; Missing for no rule,
  nobody, or another bypass; Not known otherwise, never Passed.
- The branch protection line no longer counts the bypass of that one App
  (`ConvertTo-SfRulesetBypass -MergeAppId`): the App can change main past
  every rule already. Its Your actions words now say that only the merge
  GitHub App may bypass, for pull requests only.
- The user guide and the agent guide name the new line.

**Tests.** `tests/unit/BranchRules.Tests.ps1`: 38 new cases for the state,
the boundary and the App's bypass, with two new fixtures
(`rules-full-restrict-updates.json`, `rulesets-merge-identity.json`).
`tests/unit/FactoryReady.Tests.ps1`: 10 new cases for the line.
`tests/unit/ReadmeQuickStart.Tests.ps1`: the sentence is in README.md and
`docs/design.md` exactly while this item is open; the agent guide table
leaves out the new line, as it leaves out branch protection.

**Mutation checks: 32 applied, 31 caught, 1 equivalent.** Caught: the rule
type `update`; the App's bypass mode, type and id; a reason beside the one
App; a reason with no actor (first survived; a new test catches it); the
plan answer; a failed rules read; a rule that cannot be read; no rulesets
read; active rulesets only; branch rulesets only; a ruleset with no bypass
list; the skip of the App in the branch protection bypass; the words "also
with no pull request"; the skip of the App's good entries; the boundary's
App id; the boundary's MergeIdentity; the boundary's App id only for
merge-app (first survived; a new test catches it); seven results and the
call of the readiness line; the README and design sentences; the Your
actions words. Equivalent: the count of keys `-eq 1` mutated to `-ge 1`,
because a second key always fails the App's id or type check.

**Filed:** SF-MERGE-WORKFLOW-1 (the merge workflow, the new `mergeCall`
value, and the dispatch from each host) and SF-WORKER-ADMIN-TOKEN-1 (a PC
worker runs `gh` with the owner's admin rights, so it can change the
ruleset). Notes added to SF-READY-MERGE-BYPASS-1,
SF-READY-BYPASS-SCOPE-1, SF-ACTIONS-HOST-MERGE-1 and
SF-COORDINATOR-IDENTITY-1.

**Full suite** (after the merge of main at 4203eae): 4154 passed, 0 failed.

**Left for this item, in this order:** SF-WORKER-ADMIN-TOKEN-1; then the
owner's steps of action 14; then the sandbox probe in "What it must prove",
with the dispatch on a tag named `main` and the re-run of an old run
(SF-MERGE-WORKFLOW-1).

## Review fix round (2026-12-05)

The independent review found three must-fix points and five notes. Each
one, and what changed:

- **MUST FIX 1, a worker with admin rights can read the key.** A PC worker
  with the owner's admin account can change the branch rule of the
  environment `factory-merge`, or let admins bypass it, read
  `FACTORY_MERGE_KEY` in a run of its own branch, and put the setting
  back. The key stays valid, and the readiness line still says Passed.
  Fixed in words: `docs/design.md` (a new first decision bullet, a key
  rotation bullet, the "nobody reads" rule, What stays open), README.md
  (the sentence after the guard sentence), docs/owner-actions.md action 14
  (a bold "Do not start this action yet" bullet, the key rotation, the
  "only until step 27" text), and the user guide. SF-WORKER-ADMIN-TOKEN-1
  now covers the read of the key as well as the ruleset, and it comes
  before action 14. The remaining proof of this item is in that order.
- **MUST FIX 2, a re-run keeps its old commit.** A re-run of an old
  merge run keeps its old `GITHUB_SHA` and gets the key. The design and
  SF-MERGE-WORKFLOW-1 now say that the merge job refuses to run unless its
  commit is the current head of the default branch or the factory pin,
  with the quote from Re-running workflows and jobs. SF-MERGE-WORKFLOW-1
  and this item have a re-run probe line.
- **MUST FIX 3, out-of-date texts.** The board line, the What it is text
  and a proof line of SF-READY-MERGE-BYPASS-1, and the comment of
  `ConvertTo-SfRulesetBypass` in `BranchProtection.ps1`, no longer say
  that every bypass is Missing.
- **NOTE, "So no account can merge".** The Missing words for nobody now
  say that no sandbox run has measured that the rule stops each merge.
  Test changed in `FactoryReady.Tests.ps1`.
- **NOTE, "Branch or tag".** The design uses the page's words, the probe
  dispatches on a tag named `main`, and action 14 step 23 keeps the rule
  type Branch.
- **NOTE, the admin bypass quote.** The design and action 14 step 24 have
  GitHub's exact sentence.
- **NOTE, `update_allows_fetch_and_merge`.** The state reads the flag.
  True gives others, with a sentence, beside the App and with nobody. A
  rule with no boolean gives Not known. Four new cases in
  `BranchRules.Tests.ps1`.
- **NOTE, the agent guide.** The merge identity line is in the results that
  an owner sees after the install (Missing, or Not known when GitHub
  refuses the read). An agent never does action 14 on a real target. The
  heading now says three results.

**Mutation checks in this round: 7 applied, 7 caught.** The read of the
true flag; the read of a flag that is not a boolean; the reason for that
flag; the others sentence; the others answer with nobody; the others answer
beside the App; the "not measured" words for nobody.

**Full suite after the fix round** (main at 4203eae merged in): 4158
passed, 0 failed; the node tests passed.
