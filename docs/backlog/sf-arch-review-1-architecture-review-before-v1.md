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
