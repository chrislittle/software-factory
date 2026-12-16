# SF-DECIDER-WORKFLOW-1: no decider workflow writes the answer with the decider GitHub App's token

**OPEN.** Filed 2026-12-14 by SF-DECIDER-SOURCE-1. Kind: code, design and probe.

> **Open board** | Stage 1: pieces | 6 | **SF-DECIDER-WORKFLOW-1** | **No decider workflow writes the answer with the decider GitHub App's token, so no decider answer can count** |

## What is wrong

Design section 5, The decider's identity, makes the decider GitHub App of
the owner the decider's identity. Its key goes in the environment secret
`FACTORY_DECIDER_KEY` of the environment `factory-decider`, which allows the
default branch only. The decider workflow
`.github/workflows/factory-decider.yml` makes an installation token and
gives it to the Claude Code GitHub Action in `github_token`.

Nothing writes that workflow yet. The bootstrap does not offer it, and the
work-type registry has no decider work type that starts it. So even after
the owner makes the App (docs/owner-actions.md, action 16), no answer comes
from the App's login, and each new job with a missing job fact waits for
the owner.

## What it must prove

- Design section 5 first: what starts the workflow (`workflow_dispatch`
  from the coordinator, or `issue_comment` on the question record; with
  SF-DECIDER-FIRE-1), and how the step that makes the token is pinned (a
  full commit SHA).
- A template of the workflow in the factory, and the bootstrap's offer of
  it, with Pester tests: the job references `factory-decider`, its
  `permissions:` are the narrowest that work, every action is pinned by its
  full commit SHA, and no value from an issue or a comment reaches a `run:`
  step through `${{ }}` (the security-review skill, Injection).
- The workflow takes its prompt from the default branch, never from a job
  branch, and the prompt writes one answer comment in the form of
  `New-SfJobFactsAnswerComment` (SF-DECIDER-PROMPT-1).
- The Claude credential (`ANTHROPIC_API_KEY` or `CLAUDE_CODE_OAUTH_TOKEN`)
  is inside the spend limits that the owner set (hard rule 7); the design
  says how. Today nothing enforces `claudeApiUsdPerMonth`, and a
  `CLAUDE_CODE_OAUTH_TOKEN` draws on the owner's Claude plan, not on API
  credit.
- `runs-on` follows design section 5, The decider's identity, Where the
  decider workflow runs: a GitHub-hosted runner on a public target, the
  owner's builder-only pool of single-use self-hosted runners on a private
  target, never a runner of the target's CI. A test holds the template to
  that rule. A sandbox run on the builder-only pool measures that the job
  starts there and gets the environment's secret.
- No unit test runs a workflow, makes a token or calls Claude (hard rules 2
  and 7). The sandbox run is SF-DECIDER-SOURCE-1, What it must prove.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

Finding 11 (should fix): the catalogue says things that are not true. `routine-decider` and `claude-api-decider` are on (catalogue lines 354-391), but design lines 1997-2003 say such an answer counts for nothing; the two Claude reviewers say proven (catalogue lines 168, 194) and no run is recorded; a Copilot-only owner is told to make a Claude Code Desktop task (`PcWorkerStart.ps1:498`).

## Note from SF-FIRST-RUN-LIST-1 (2026-12-16)

The first end-to-end run uses the GitHub Actions coordinator (rank 6 of
the list in SF-FIRST-RUN-LIST-1). That coordinator writes its question
record with `GITHUB_TOKEN`, and an event that `GITHUB_TOKEN` makes starts no
new workflow run, except `workflow_dispatch` and `repository_dispatch`
(design section 14.5). So on this host, the `issue_comment` candidate of
design section 5 starts no decider run, and `allowed_bots` does not change
that. Design section 5 must say so when this item chooses the trigger.

## Note from SF-WORKTYPE-STARTER-SET-1 (2026-12-16)

The catalogue now has the entry `decider-workflow`, with the proof
`not-built`. It is in the starter set, and the bootstrap sets it off until
this item builds it. The role check no longer stops the install for a
missing decider: each job with a missing job fact waits for the owner. When
this item builds the workflow, it sets the proof to `to-prove`, and it
decides in the design whether the role check requires the decider again.

When this item changes the proof, it also changes the role-check reason in
`RegistryRoles.ps1`: today any proof other than `not-built` gives "is off".
A `to-prove` entry that is on in the file but that the owner did not accept
must get a true reason (re-check of SF-WORKTYPE-STARTER-SET-1, note).
