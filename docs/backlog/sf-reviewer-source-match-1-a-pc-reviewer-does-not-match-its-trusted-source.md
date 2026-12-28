# SF-REVIEWER-SOURCE-MATCH-1: a reviewer on the PC posts with no GitHub App, so its verdict does not match the reviewer's trusted source

**DONE 2026-12-28.** PR: fix/sf-reviewer-source-match-1-place-and-source-agree. Filed 2026-11-29 by SF-ARCHITECTURE-DOC-1 (the fact-check of the architecture document). Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-REVIEWER-SOURCE-MATCH-1** | 2026-12-28. **The install's report and the readiness check now say when a reviewer runs where its verdict cannot count, and what to do** |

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

## Done (2026-12-28)

**The first fact above is partly old.** The two PC reviewers are still in the
catalogue with `runsOn` `pc`, but both are off since
SF-WORKTYPE-STARTER-SET-1 (2026-12-16). A new install sets on the two Claude
cloud reviewers, and their place matches the source that the install writes.
The mismatch is left in a target that has a PC reviewer on: an older install,
or an owner who set it on. No report said it there.

What changed:

- **One rule**, `Get-SfReviewerSourceMatch`
  (`src/SoftwareFactory/Private/bootstrap/ReviewerSourceMatch.ps1`). For each
  reviewer and security reviewer that is on, it gives the record reader's own
  matcher a comment of the shape of the place. The answer is match, no match
  or Not known. A place that nobody measured is Not known, never a match.
- **Your actions** of the install has a text for each reviewer that does not
  match or is Not known. The text about the shared account says "this works"
  only when each reviewer matches.
- **The readiness check** has a new line, Reviewer source. The Passed text of
  Reviewer identity now says what the settings file trusts. It said how the
  reviewers post, which it does not read.
- **The design**, section 5, has "Where each reviewer posts from", with the
  measured facts and what is not measured. A test holds its table to the rule.
- The agent guide, the user guide, the architecture document and three work
  items said the old state, and are corrected.

No refusal changed. No place, no on or off value and no trusted source
changed. The texts tell the owner not to trust the owner's login with no
GitHub App, because a builder on the PC posts the same way. Where reviewers
run stays the owner's decision (SF-REVIEWERS-OFF-PC-1).

What is not proven: the shape of a comment from Anthropic's cloud is measured
on a cloud scheduled task, not on a reviewer. The Passed text says so, and
SF-CLOUD-REVIEWERS-1 has the measurement to do. No target can have Reviewer
identity and Reviewer source both Passed until SF-REVIEWER-APP-1 is built:
the first needs a reviewer GitHub App, and no reviewer posts as one.

**Tests:** `tests/unit/ReviewerSourceMatch.Tests.ps1`, 41 tests. They drive
the install's plan for `-Tools claude` with each coordinator host and the
real record reader. They failed before the code. Changed on purpose:
`FactoryReady.Tests.ps1` and `ReadmeQuickStart.Tests.ps1` (one more line),
and `AgentGuide.Tests.ps1` (one more rule for the agent).

**Mutation checks: 40 applied, 40 caught.** One survived at first: a text for
both roles when a reviewer that matches fills only one of them. It got a test,
and the mutation is caught now.

**New items:** SF-REVIEWER-START-MATCH-1 (the coordinator starts the first
reviewer of the registry, also when its verdict cannot count) and
SF-REVIEWER-APP-ORDER-1 (the owner's steps put the reviewer GitHub App in the
trusted sources before a reviewer posts as it).

**The independent review** found one defect and two smaller points:

- The agent guide said "Seven results" above a list that now has eight. The
  sentence has no count now, and a test holds it.
- The agent guide said that a reviewer on the PC always gives Missing. That is
  true only with the sources that the install writes. The guide says so now,
  and a test holds it.
- Reviewer source can be Passed for a reviewer that is on but that the owner
  has not accepted. This stays: the line answers only if the place and the
  source match, and its text says only that.
