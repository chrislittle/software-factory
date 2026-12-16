# SF-REVIEWER-SOURCE-MATCH-1: a reviewer on the PC posts with no GitHub App, so its verdict does not match the reviewer's trusted source

**OPEN.** Filed 2026-11-29 by SF-ARCHITECTURE-DOC-1 (the fact-check of the architecture document). Kind: design and code.

> **Open board** | Stage 1: pieces | 14 | **SF-REVIEWER-SOURCE-MATCH-1** | **The Claude reviewer runs on the PC, but its verdict counts only when it comes through the Claude GitHub App** |

## What it is

Three facts on `main` do not fit together:

- The work-type catalogue
  (`src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json`) gives
  `claude-reviewer` and `claude-security-reviewer` `runsOn` `pc`.
- The install writes the trusted source of both kinds as the owner's login
  through the GitHub App `claude` (`Get-SfDefaultTrustedSource`), the way a
  Claude Code cloud scheduled task posts.
- A comment that `gh` posts from the PC carries the owner's login and no
  GitHub App (measured 2026-11-29, design section 5, SF-BUILDER-SOURCE-1).
  `Test-SfTrustedCommentAuthor` compares the GitHub App with its case, and
  null does not match `claude`.

So a verdict that a reviewer posts from the PC, as the catalogue says it
runs, does not count. The coordinator reads the reviewer as running, and the
merge proof finds no review. The job waits at Review.

SF-REVIEW-BAKEOFF-1 decides where reviewers run, SF-RECORD-WRITE-1 decides
who writes the record line, and SF-REVIEWER-APP-1 gives the reviewer its own
GitHub App. None of them says that the catalogue and the trusted source of
today disagree.

## What it must prove

- The catalogue's place for each reviewer and the trusted source that the
  install writes for that reviewer match, or the install's report says that
  they do not.
- A test drives the install's plan for `-Tools claude` and the record reader
  with a verdict comment of the shape the chosen place posts, and the record
  counts.
- The design says where each reviewer posts from, and with which identity.

## Note from SF-WORKER-START-PC-1 (2026-12-05)

The PC command now checks the source before it starts a PC reviewer. It
posts a claim and starts the reviewer only when `Test-SfWorkerEndAuthor`
accepts its own login for that kind of worker. With the settings that the
bootstrap writes, it does not, so the command starts no PC reviewer and
its report says why. The scripts of the PC reviewers are not built
(SF-REVIEWER-RULES-CHECKOUT-1). The record line that a reviewer posts is
the form on main today; feat/sf-record-write-1 changes that form.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).
