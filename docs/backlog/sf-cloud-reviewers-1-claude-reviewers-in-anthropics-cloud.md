# SF-CLOUD-REVIEWERS-1: the Claude reviewer and the Claude security reviewer also run in Anthropic's cloud

**OPEN.** Filed 2026-12-02 by SF-README-CLOUD-BUILDER-1. Kind: work types.

> **Open board** | Stage 1: pieces | 13 | **SF-CLOUD-REVIEWERS-1** | **A Claude job can be built in Anthropic's cloud but not reviewed there, because the scripts of the two Claude cloud reviewers are not built** |

## What it is

The catalogue has a Claude cloud builder (`anthropic-cloud`), but the
Claude reviewer and the Claude security reviewer have only `pc` entries.
The owner wants the factory to run with nothing pressed (design section 12,
2026-11-30), and the PC is a choice, not a need. A target with its PC work
types off has no Claude review.

Each run of a cloud scheduled task is a Claude Code on the web session
(https://code.claude.com/docs/en/claude-code-on-the-web, read 2026-12-02).
A run waits when a permission prompt appears, until someone answers it
(https://code.claude.com/docs/en/routines, read 2026-12-02). A reviewer
prompt must not cause one.

## What it must prove

- Two catalogue entries, Claude cloud reviewer and Claude cloud security
  reviewer, on `anthropic-cloud`, to prove, with samples and tests.
- Each starts by the same trigger as the Claude cloud builder
  (SF-WORKER-START-CLOUD-1), and reads the rules from the default branch
  (design section 5, SF-REVIEWER-RULES-CHECKOUT-1).
- A sandbox run: each writes its record line on the exact commit, with
  nothing pressed.
- The README picture and design section 9 name them.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

## Note from SF-FIRST-RUN-LIST-1 (2026-12-16)

The first end-to-end run needs this item: rank 13 of the list in
SF-FIRST-RUN-LIST-1. The owner decides before it is built. He first sees a
picture of where each part of the factory runs.

## Note from SF-WORKTYPE-STARTER-SET-1 (2026-12-16)

The catalogue now has the two entries, `claude-cloud-reviewer` and
`claude-cloud-security-reviewer`, on `anthropic-cloud`, to prove, with no
`measuredBy`. Both are in the starter set, so a new install sets them on.
They have no script templates. `tests/unit/StarterSet.Tests.ps1` names their
six templates as missing, exactly. When this item adds them, that test
fails until the list `pendingTemplates` is empty. The samples and the
sandbox run of What it must prove are still open.

## Note from SF-REVIEWER-SOURCE-MATCH-1 (2026-12-28)

"What it is" above was true when it was filed. Since
SF-WORKTYPE-STARTER-SET-1 the catalogue has the two cloud entries, and a new
install sets them on. The trusted source that the install writes matches the
way a cloud scheduled task posts. That is measured for a cloud scheduled
task, not for a reviewer. So the sandbox run of this item also records the
login and the `performed_via_github_app` of each reviewer's comment. If they
are not the owner's login and `claude`, `Get-SfReviewerPlacePost` and the
table of design section 5 (Where each reviewer posts from) change.
