# SF-ARCH-REVIEW-1: an independent architecture review of the whole factory before v1, with every finding fixed or filed

**OPEN.** Filed 2026-11-29 at the owner's request. Kind: review and code.

> **Open board** | Open work | 70 | **SF-ARCH-REVIEW-1** | **Nobody has reviewed the factory as one system before v1** |

## What it is

The owner asked for an architecture review of the whole factory at the end
of the build, run by a separate agent on Fable 5.2 at x-high effort. The
review looks at the factory as its owner, its maintainer and its architect,
who wants to share it with people who have different skills and different
tools (some use Claude, some use only GitHub Copilot).

The review covers nine questions:

1. Fragility: does one failed task or script stop the whole factory?
2. Flows: does the factory poll where an event or webhook would tell it of a
   change? Would one store of record, fed by events, be simpler than many
   separate reads?
3. A flow diagram and a system map: can a novice follow them? How could they
   be simpler for others?
4. Reliability of each part: retry, queue (where needed) and cache.
5. Setup: how easy is it for a novice to install and bootstrap the factory?
6. Operational excellence: is it easy to maintain, extend and change? Do CI
   and the delivery practices follow good practice?
7. Sharing: can people with only some of the tools use it?
8. Portability: can a team that has only Microsoft services (GitHub Copilot
   coding agent, Copilot code review, Copilot CLI, GitHub Actions, Azure) and
   no Anthropic service run every layer: the coordinator, the builder, the
   reviewers, the decider, the merge call and the app? For each layer, the
   review names the Microsoft-only path, whether it is built and measured,
   and what is missing.
9. The install flow and the app's home: can a person install and run the
   factory on any PC with no Claude desktop app? The app is a claude.ai
   artifact today. Does the factory need a real desktop app (or a page that
   GitHub Pages or Azure Static Web Apps hosts) so that the control panel
   works for a person with no Claude account? The review compares the
   choices and recommends one. The owner's limits (2026-11-29), which bind
   the choice:
   - Security comes first. The app is never on a public web page.
   - The app needs no Azure. A team that uses only Anthropic must be able to
     run it, and so must a team that uses only Microsoft.
   - More than one install type is allowed, but each must be clean, easy and
     simple. One method that meets many needs (for example one desktop app
     that installs, bootstraps and shows the control panel) is better than
     several different install types.
   - The install must not show a security warning on the PC. The review finds
     out, from the vendors' documentation with the date read, what that needs
     on each platform (for example code signing on Windows, and signing and
     notarization on macOS), what it costs, and what the owner must do. A
     signing certificate and its key are the owner's: the build session never
     holds the key, and a paid certificate is the owner's decision. The review
     also says which install methods need no signing (for example a script or
     a package from a trusted package manager).
   - A change to where the app lives is an architecture decision: it goes
     into docs/design.md first, with the reasons, and gets the security pass.

Each finding is fixed and tested, or filed as its own item. A design change
goes into docs/design.md first. The owner's direction (2026-11-29): the build
session improves the factory itself from the findings the same day, and
builds a missing part when the goals need it. Azure stays inside the
session brief's limit: a test resource group in the owner's Visual Studio
subscription, deleted after the test.

## The documents part (2026-11-29, branch docs/sf-arch-review-1-design)

The review ran on 2026-11-29. Its report is
`docs/reviews/2026-11-29-architecture-review.md`, with what happened to each
finding. This branch changes documents only:

- `docs/design.md`: "How a job moves" and three Mermaid diagrams replace the
  two claude.ai links; design rule 3 changes; section 14 holds nine
  decisions, each marked "decided 2026-11-29 from SF-ARCH-REVIEW-1; the
  owner can reverse it"; sections 3, 3a, 4, 5, 7, 9, 10, 11, 12 and 13 point
  to them.
- `docs/owner-actions.md`: actions 6 to 10 (licence and public, branch
  protection, the PowerShell Gallery account and key, the Windows CI spend,
  the decisions to read).
- New items: SF-RETRY-1, SF-READ-WAIT-1, SF-PAUSE-WORKERS-1,
  SF-WORKER-TIME-LIMIT-1, SF-CONFLICT-NO-CI-1, SF-WAKE-LABEL-1,
  SF-ACTIONS-HOST-1, SF-COORDINATOR-EVENTS-1, SF-SPEND-LIMIT-1,
  SF-APP-READ-GROWTH-1, SF-FACTORY-RELEASES-1, SF-CATALOGUE-NEEDS-1,
  SF-PRODUCT-NAMES-1, SF-CI-WINDOWS-1, SF-SHARING-FILES-1,
  SF-COORDINATOR-IDENTITY-1, SF-INSTALL-CLEAN-PC-1, SF-GALLERY-PUBLISH-1,
  SF-QUICK-START-1 and SF-TEST-SPEED-1.
- Items changed: SF-COORDINATOR-HEARTBEAT-1 (the independent heartbeat),
  SF-STEP-INPUT-1 (one job reader), SF-APP-ANY-1 (the viewer is decided).

Findings Q1.2 (the protection read), Q5.1, Q5.2 and Q5.3 go to the
bootstrap's branch, and `Start-SfApp` to the local app server's branch, the
same day. This item stays OPEN until those branches and the summary page
are done.

**Independent read of the documents part (FIX FIRST), and what changed:**

1. The PowerShell Gallery key was a repository secret. Now the owner
   publishes from his own PC; the threat and the rule are in design section
   14.6, owner action 8 and SF-GALLERY-PUBLISH-1.
2. "No code signing is needed" was stated as fact. It is now to prove by
   SF-INSTALL-CLEAN-PC-1, with signed scripts as the fallback.
3. Vendor facts with no page. The build session read each GitHub and Claude
   page again on 2026-11-29 and added it. Two facts changed: a pull request
   opened with `GITHUB_TOKEN` gets runs that wait for an approval, and
   required reviewers work only in a public repository. `gh` on runners is
   now "not verified". Section 5's event caps now match the routines page.
4. The recommended diagram now has dotted lines and its own legend.
5. Design rule 3 quotes the old rule and names the coordinator, the
   heartbeat workflow and the workers on a GitHub-hosted runner; the
   decider is not decided. SF-COORDINATOR-HEARTBEAT-1 matches.
6. The Azure Functions app is "not built" in every place.
7. Section 12 names the GitHub Actions host and the real condition for the
   Azure Functions app.
8. "One command installs every tool" now says PowerShell 7 and `gh` come
   first. The PowerShell Gallery's trust prompt is recorded by
   SF-INSTALL-CLEAN-PC-1 and is the owner's call (owner action 10).
9. Owner actions 6, 7, 9 and 10 say where to answer; action 7 has a "Do
   this" line.

Notes put into items: SF-ACTIONS-HOST-1 (probe 4 needs a public sandbox or
a paid plan: every sandbox repository is private, measured 2026-11-29),
SF-WAKE-LABEL-1 (the remove is a second run), SF-READ-WAIT-1 (the count
write fails while GitHub is down), SF-RETRY-1 (the waits from GitHub's page).
The section 5 heading and the system map (the app reads a snapshot) are
fixed.

## What it must prove

- The review report, with each finding and what happened to it.
- Each fix has its test and mutation check, like any other change.
- A summary page (an HTML artifact) for the owner: architecture, key
  decisions, findings, tests and diagrams, and a table of each layer with
  its Anthropic path and its Microsoft-only path.

## Review of 2026-12-16

A second independent architecture review ran on 2026-12-16. A separate
agent on Claude Fable 5.2 at extra-high effort read `main` at commit
c2fc9f2. It read only and changed nothing. The build session checked a
sample of its evidence lines in the code. Each file:line below is a line of
`main` at c2fc9f2.

**This item stays OPEN.** The owner asked for one more review before v1.

### Summary

Each part is well built and tested alone. But no job has gone from a job
ticket to a merge on any host. A new install today starts no worker. It
also gets no review that counts.

The work grew wider, not end to end. The scope freeze of design section
14.10 did not hold. Since the freeze commit f74f588:

| Measure | At f74f588 | At c2fc9f2 |
|---|---|---|
| Exported cmdlets | 9 | 18 |
| Settings schema version | 2 | 9 |
| Lines of the module | 13,286 | 21,634 |
| Lines of `docs/design.md` | 3,256 | 7,395 |
| Item files | 231 | 381 (283 open, 92 done) |

Agents filed 155 items after 2026-12-02 and closed 37. A Windows target has
no builder outside the owner's PC.

### Findings

| # | Finding | Severity | Evidence | Items |
|---|---|---|---|---|
| 1 | No end-to-end run, and the scope freeze did not hold. | Blocks v1 | The measures above. | SF-FLOWS-1; new: SF-FIRST-RUN-LIST-1 |
| 2 | A new install cannot move a job. | Blocks v1 | The install writes no start script (`BootstrapPlan.ps1:1340-1347`). Intake and the decider are not built. The install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`), and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`). No cloud reviewer exists. For a Copilot owner, the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`). | SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1, SF-WORKTYPE-SCRIPTS-GATE-1, SF-REVIEWER-SOURCE-MATCH-1, SF-CLOUD-REVIEWERS-1, SF-ACTIONS-HOST-PR-1, SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1, SF-INTAKE-1, SF-DECIDER-WORKFLOW-1 |
| 3 | A Windows target has no builder off the PC. | Blocks the main goal | `src/routines/cloud-worker.prompt.md` steps 3 and 9 install Linux PowerShell and the factory's own test tools for every target. The runner pool is Ubuntu (design line 3772). Routing knows only `pc-tools` and `local-suite` (`JobRouting.ps1:236-246`). The PC worker clone limit is 180 seconds and the path limit is 160 (`PcWorkerStart.ps1:50,141-146`). The factory's CI runs on Linux only. | SF-WINDOWS-BUILDER-RUNNER-1, SF-CI-WINDOWS-1, SF-BUILDER-SETUP-FROM-CI-1, SF-CLOUD-TEST-TOOLS-1, SF-SETTINGS-BUILDER-RUNNER-1; new: SF-WINDOWS-BUILDER-CLAUDE-1, SF-PC-CLONE-LIMIT-1 |
| 4 | One merge to the factory's `main` reaches every target with a cloud scheduled task coordinator at once. | Blocks sharing | The coordinator prompt imports the module from the default branch (step 4). The version is 0.1.0, with no tag. | SF-FACTORY-PIN-1, SF-FACTORY-RELEASES-1 |
| 5 | A coordinator that stops tells nobody. | Should fix | `Invoke-SfCoordinatorRun.ps1:59-80,118-131`. The GitHub Actions host has no schedule (`factory-coordinator.yml:13-30`). | SF-COORDINATOR-HEARTBEAT-1, SF-ONE-COORDINATOR-1, SF-READ-WAIT-UNCOUNTED-1 |
| 6 | One job that throws ends the run for the jobs after it. | Should fix | No try for each job (`Invoke-SfCoordinatorRun.ps1:167-173`). The catch-all (`CoordinatorRun.ps1:853-858`) calls a stop path with no try (630-647). | new: SF-RUN-JOB-ISOLATION-1 |
| 7 | A short GitHub fault becomes hand work for the owner. | Should fix | Failed reads count runs, not time (`Get-SfNextStep.ps1:635-651`). A wait for the owner never clears itself (591-602). The sweep skips such jobs (`CoordinatorJob.ps1:856`). | new: SF-READ-WAIT-TIME-1 |
| 8 | The design keeps two coordinator hosts equal, and neither is proven. | Should fix | The cloud scheduled task waits for the hourly run at three hand-offs. Its lock rests on two facts that nobody verified (`CoordinatorLock.ps1:18-21`). The review advises: prove the GitHub Actions host first and park the other. This meets an owner rule: a private target must not use included minutes (design line 3590), but the template fixes `ubuntu-latest`. | SF-WAKE-LABEL-1, SF-ACTIONS-SPEND-1; new: SF-COORDINATOR-HOST-CHOICE-1 |
| 9 | The setup is too heavy for a new team. | Should fix | Your actions has 16 to 18 lines. The setup needs 4 to 6 GitHub Apps, 5 environments, a token that expires, and cloud scheduled tasks made by hand. Environment secrets need a public repository or a paid plan (design lines 1953-1955, 2284-2287). Your actions sends the owner to this repository's build log by action number (`BootstrapPlan.ps1:1168,1256,1279,1320`). SF-QUICK-START-2 covers one task only. | new: SF-SETUP-LEVELS-1, SF-OWNER-SETUP-GUIDE-1, SF-PLAN-TABLE-1 |
| 10 | The one install method cannot ship. | Blocks v1 | The module reads files outside its folder (`Start-SfApp.ps1:61`; `WorkTypeRegistry.ps1:19`). The manifest has no GUID. | In this order: SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1, SF-INSTALL-CLEAN-PC-1, SF-APP-LOCAL-2 |
| 11 | The catalogue says things that are not true. | Should fix | `routine-decider` and `claude-api-decider` are on (catalogue lines 354-391), but design lines 1997-2003 say such an answer counts for nothing. The two Claude reviewers say proven (catalogue lines 168, 194), and no run is recorded. A Copilot-only owner is told to make a Claude Code Desktop task (`PcWorkerStart.ps1:498`). | SF-REGISTRY-PROOF-1, SF-TOOL-PARITY-1, SF-DECIDER-WORKFLOW-1 |
| 12 | The documents are too large and behind `main`. | Should fix | The design has 81,806 words. `docs/architecture.md:136` says 10 cmdlets (18 are exported). Lines 341-344 say schema versions 4, 2 and 4 (9, 3 and 5 are true). Line 459 says `actions: read` (it is write). `README.md:314` and `docs/agent-guide.md:204` say settings version 4 (9 is true). Design section 11 says the owner approves in the app (lines 5068-5070); the app only pauses. The pictures date from 2026-11-29. | SF-ARCHITECTURE-DRIFT-1, SF-README-STATE-1, SF-DESIGN-PICTURES-1, SF-ITEM-FILING-CAP-1; new: SF-DESIGN-SPLIT-1 |
| 13 | Structure to cut. | Should fix | Nine settings versions exist, with no real target. 18 catalogue entries name 54 scripts; 12 of them exist, and the install copies none. Spend limits are required in the settings file, and no code obeys them. | SF-WORKTYPE-SCRIPTS-ROLES-1, SF-SPEND-LIMIT-1; new: SF-SETTINGS-FREEZE-1, SF-WORKTYPE-STARTER-SET-1 |
| 14 | Later work. | Later | No cache, and the same reads again. Each finished CI run steps every job. Two writers of the status comment. CI does not run the guard's mutation list. `Get-SfNextStep` has 587 lines. | SF-COORDINATOR-READS-1, SF-LOCK-SIZE-1, SF-GUARD-READ-COST-1, SF-MERGE-COMMAND-WRITERS-1, SF-JOB-READER-1, SF-STEP-GUARD-JOIN-1, SF-GUARD-MUTATION-CI-1; new: SF-CI-EVENT-ONE-JOB-1 |

Each existing item above has a note from this review with its evidence.
Every item that the review names exists on `main`.

**Found sound:** the guard and the merge proof; the boundary and its retry
rule; steps that are safe to run again; the install (one pull request,
never a push to `main`); the local app server; CI; one label fixture for
both languages.

### The nine questions

1. **Fragility.** One job seldom harms another. But a coordinator that
   stops, one bad settings edit or one bad factory merge stops everything,
   and nobody is told.
2. **Flows.** Keep GitHub as the one store. The cloud scheduled task polls
   each hour at three hand-offs; the GitHub Actions workflow has an event
   for each. A second store adds a host and gains nothing.
3. **Diagrams.** The design has seven pictures, and some are false today. A
   novice needs two: where each part runs and as which account, and how a
   job moves.
4. **Reliability.** The retry is good. There is no cache, no recovery of a
   lost event, and some waits have no end.
5. **Setup.** Not ready for a novice.
6. **Operations.** Tests and CI are strong. Scope control, releases and the
   size of the documents are weak.
7. **Sharing.** Not yet. Every role posts as one person, and no pin
   protects a second owner.
8. **Portability.** No team can run every layer today. The Microsoft-only
   path has no reviewer that counts, no decider and no builder that starts.
9. **The app's home.** Keep one PowerShell Gallery module, with
   `Start-SfApp` on 127.0.0.1 and the agent prompt as the front door. No
   desktop shell before v1. Drop the Claude artifact as a second home.
   Decide signing only from the result of SF-INSTALL-CLEAN-PC-1.

### What the owner decided

On 2026-12-16 the owner restated the scope freeze (design section 14.10):
no new part starts until SF-FLOWS-1 records one end-to-end run.
SF-MODEL-CHOICE-1 and SF-REVIEW-MODE-1 are paused under it.
