# SF-README-REVIEW-1: the README says only what is true on main, for a newcomer

**DONE 2026-11-29.** PR: docs/sf-readme-review-1. Filed 2026-11-29 at the owner's request. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-README-REVIEW-1** | 2026-11-29. **The README says what the factory is, who it is for, how a job moves and what each team can do on main today** |

## What it is

The owner found stale and wrong sentences in README.md. One example: the
README said that the repository is private, and that its owner must give each
reader access, after the repository went public on 2026-11-29. Pull request
46 (branch `docs/readme-public`) fixed that line. This branch starts from it.

Review README.md line by line against what is true on `main`, and fix every
wrong, stale, unclear or unproven sentence. Write for a newcomer: what the
factory is in two sentences, who it is for, a small picture of how a job
moves, the quick start, what each kind of team can and cannot do today, and
where Your actions are. Do not add a demo mode or a user guide here: they
are SF-APP-DEMO-1 and SF-USER-GUIDE-1.

## What it must prove

- `tests/unit/ReadmeQuickStart.Tests.ps1` passes: every command in README.md
  has the real parameters, and the quick start has at most 12 lines.
- The gates ProductNames, FactoryWords, NoLiveIdentifiers, SourceHygiene and
  Ledger pass.
- Each changed sentence is checked against the code, `docs/design.md`,
  `docs/owner-actions.md` or an item file on `main`.

## Done (2026-11-29)

**What changed in README.md.** Each fact was checked against `main` (the
code, the catalogue, the design, `docs/owner-actions.md` and the item files):

- New at the top: what the factory is (two sentences), who it is for, and
  what is true today: the parts ran only in sandbox repositories, and the
  factory does not merge by itself (owner action 1 holds the merge flow).
- The old status line "designed 2026-11-28; being proven against
  `factory-sandbox`" is removed: it was a day old and said nothing about what
  works.
- New: "How a job moves", a small Mermaid picture of the moves on `main`
  (solid) and not on `main` (dotted: the decider), with four lines under it.
- New: a table of the three kinds of team (coordinator, builder, reviewer,
  security reviewer, merge), with "proven" and "to prove" from the catalogue.
- "What no coordinator does yet" is split into "What every team can do
  today" and "What no team can do yet". New lines: the coordinator does not
  choose the work type (measured in the SF-COORDINATOR-1 live run), and the
  guard cannot yet prove who wrote a SHIP verdict (SF-VERDICT-SOURCE-1).
- Claude only: "It is built, and it is not proven (SF-COORDINATOR-1)" was
  wrong. It now says the cloud scheduled task ran live in `factory-sandbox`,
  two runs at once acted once, it installs the pinned PowerShell 7.5.4 with a
  hash check, it sent no push notification, and ten runs in a row are not
  measured (SF-COORDINATOR-LIVE-1).
- Claude only: the two lines about the time the repository was private are
  removed. The line about the GitHub Actions coordinator moved to Copilot
  only, where it applies.
- Copilot only: new line that a Copilot-only bootstrap ran in
  `factory-sandbox-new` (SF-ACTIONS-BOOTSTRAP-1). "Has no hourly backstop"
  became "has no hourly backstop by default", with where the lines to add
  one are. The spend limits line names the settings file and
  SF-ACTIONS-SPEND-1.
- Get the factory: one sentence with three facts became two sentences;
  "you may read it but not reuse it" became the words of owner action 6.
- The readiness check: branch protection is read from a branch protection
  rule or a ruleset (`BranchProtection.ps1`).
- The control panel: new lines for the approved layout, real data only with
  "Not known yet" and the reason, and no owner action but the pause.
- The merge command: new line that it is the only way a job merges today.
- New: "Coming" (SF-APP-DEMO-1, SF-USER-GUIDE-1) and "Changes to this
  repository" (the ruleset "protect main", and the approval of fork pull
  request workflows of outside contributors, from `docs/owner-actions.md`).

**Tests.** No test changed. The six gates pass on the new README.md and the
new item files: ReadmeQuickStart 11, ProductNames 35, FactoryWords 19,
NoLiveIdentifiers 21, SourceHygiene and Ledger (counts in the pull request).

**Mutation checks: 5 applied, 5 caught.** Each gate was checked to read the
new files: a planted defect, the gate run, and the file restored in a
`finally` (`git status` clean after):

- the Claude-only command shows `-Tool`: ReadmeQuickStart failed ("has no
  parameter -Tool");
- "(formerly routine)" removed: ProductNames failed (the old name is not said
  once in brackets);
- "routine" in prose: ProductNames failed (`README.md:43 routine`);
- a target's product word in prose: FactoryWords failed;
- the board line of SF-APP-DEMO-1 broken: Ledger failed (an open item off
  the board).

**Found on the way, filed:**

- SF-APP-DEMO-1: a demo mode of the control panel (the owner's request).
- SF-USER-GUIDE-1: a user guide for a new owner (the owner's request).
- SF-DESIGN-PICTURES-1: the job flow picture in `docs/design.md` still says
  the coordinator is on an open branch.
- SF-README-STATE-1: nothing fails when README.md calls an item not done
  after it closed. That is how the README became stale.
