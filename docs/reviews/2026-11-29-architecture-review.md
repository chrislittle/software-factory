# Architecture review of the Software Factory, 2026-11-29

Item: SF-ARCH-REVIEW-1. A separate agent on Fable 5.2 at x-high effort read
the whole factory on 2026-11-29. It read `main` at commit 6f8587c and the
open coordinator branch at commit e55c655. The full suite on `main` passed:
1262 Pester tests and 63 node tests.

The review answered nine questions from the item file. This page keeps its
findings, in plain words, and says what happened to each one. The decisions
are in `docs/design.md` section 14.

The marks:

- **Build now**: the review asked for code the same day.
- **Design**: `docs/design.md` changes first.
- **Owner**: a decision or a spend of the owner.

Each fact about GitHub, Microsoft, Apple or Claude comes from a page that the
review read on 2026-11-29. A fact with no page is marked "not verified".

## The five largest findings

1. **High.** Nothing protects `main`. GitHub refused branch protection on
   the private repository with HTTP 403 (measured). The message asked for
   GitHub Pro or a public repository. So any worker with write access can
   push or merge outside the guard.
2. **High.** The boundary has no retry. One failed GitHub call makes a job
   wait for the owner, and the wait stays after the cause is gone.
3. **High.** Most coordinator defects come from its host, a Claude Code
   routine: the comment lock, no wake when a worker ends, one shared
   identity, the refused merge call and the run limits. The same module in a
   GitHub Actions workflow removes most of them, with no Azure. This is not
   measured.
4. **High.** No team can run the whole line today. A team with only
   Microsoft tools has no coordinator. A team with only Anthropic tools has
   no merge without a person at a PC. Intake has no code.
5. **Medium.** The install is not ready for a new owner. The bootstrap stops
   for every kind of owner, because no coordinator and no decider is
   `proven` in the catalogue. Then 10 or 11 hand actions follow, and 5 of
   them are hand edits of JSON. The app needs Claude. The review recommends
   one PowerShell Gallery module that also serves the control panel on
   127.0.0.1, with no code signing.

## Q1. Fragility

| Finding | Impact | Mark | What happened |
|---|---|---|---|
| Q1.1 No retry. The general REST call makes one `gh` call and throws (`GitHubRest.ps1`, lines 46 to 55). GitHub's best practices say: wait the time of `retry-after`, back off exponentially, and wait at least 1 second between writes (https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api). A failed step makes the job wait for the owner. | High | Build now, Design | Decided: design section 14.1. Filed: SF-RETRY-1 and SF-READ-WAIT-1. |
| Q1.2 `main` is protected only by the factory's rules. GitHub's plans page lists protected branches for private repositories under Pro and Team, not Free (https://docs.github.com/en/get-started/learning-about-github/githubs-plans). Claude's routines page says to use branch protection or rulesets to control where a run can push (https://code.claude.com/docs/en/routines.md). The bootstrap should read the protection and write one true line in Your actions. | High | Owner, Build now | Owner action 7 in `docs/owner-actions.md`. The read in the bootstrap goes to the bootstrap's branch today. |
| Q1.3 The routine host has single points of failure. A routine belongs to one account. After a lost GitHub connection it skips runs, then turns off. GitHub events over the hourly limit are dropped. A safety check can hold a run until somebody answers. The hourly backstop is the same routine. | High | Design | Decided: design section 14.5 (the host is a choice). The independent heartbeat is in SF-COORDINATOR-HEARTBEAT-1. |
| Q1.4 Any pull request event steps every open job, lowest issue first, inside a run budget of 420 seconds. The claim comes before the first read. Above about 20 jobs, some jobs are never reached. | High above about 20 jobs | Build now | Filed: SF-COORDINATOR-EVENTS-1 (it needs the coordinator branch merged). |
| Q1.5 No worker has a time limit. GitHub does not run a `pull_request` workflow while the pull request has a merge conflict (https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows, read again 2026-11-29 by the build session). Then no `CI result` comes, and the job waits with no reason. | Medium | Design, Build now | Decided: design section 14.3. Filed: SF-WORKER-TIME-LIMIT-1 and SF-CONFLICT-NO-CI-1. |
| Q1.6 The pause does not stop new workers. Only the merge proof and the guard read `factory:paused`. | Medium | Design, then code | Decided: design sections 4 and 14.2. Filed: SF-PAUSE-WORKERS-1. |
| Q1.7 Every target runs the newest factory commit, because each routine run clones the default branch. The module version stays 0.1.0, with no tag, release or change log. | High for sharing | Design | Decided: design section 14.8. Filed: SF-FACTORY-RELEASES-1. |

## Q2. Flows

The review counted the GitHub reads of one run, from the code:

- The coordinator, for one event where the job waits: 12 reads and 2 lock
  comments.
- The coordinator, for Ready to Building: 13 reads and 6 writes.
- The merge proof: 16 reads, and 2 more for each workflow file.
- The merge command: 18 reads and 4 writes.
- The app snapshot: 5 reads, 1 for each job ticket ever made, and 1 for each
  job's pull request.
- The lock issue is read 4 times in a run, every page, and it grows. The
  settings file and the registry are each read twice.

| Finding | Impact | Mark | What happened |
|---|---|---|---|
| Q2.2 Nothing wakes the coordinator when a worker ends. A routine's GitHub triggers are pull requests, releases and issues, and its schedule is once an hour at most. A builder's push and a reviewer's verdict comment start nothing, so each hand-off waits for the hourly run. | High | Design | Decided: design section 14.4 (the wake label). Filed: SF-WAKE-LABEL-1. |
| Q2.3 Keep GitHub as the one store, with no second store. Three parts read a job in three ways. Build one job reader in the boundary, with one schema. Keep the merge proof fresh. A 304 answer to a conditional request does not count against the primary rate limit (https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api). | Medium | Build now | Added to SF-STEP-INPUT-1. The lock issue growth is SF-LOCK-SIZE-1 (coordinator branch); the extra reads are in SF-COORDINATOR-EVENTS-1. |
| Q2.4 The app snapshot reads every job ticket ever made (`state=all`), so it grows with the history. Read open job tickets, and closed ones only since the last tag. | Low | | Filed: SF-APP-READ-GROWTH-1. |

## Q3. Diagrams

| Finding | What happened |
|---|---|
| The top of `docs/design.md` linked two claude.ai pages. They are private to the owner and out of date (one said the Azure Functions app was chosen). One named a real target repository and its products, against design rule 10. | Done in this branch: the links are gone. `docs/design.md` now starts with "How a job moves" (12 lines) and three Mermaid diagrams (design section 14.9). |

## Q4. Reliability of each part

- **The boundary:** no retry, no queue and no cache (Q1.1).
- **The coordinator:** each step is safe to run again, with kill-resume
  tests. The comment lock rests on two facts that are not verified: that
  comment ids follow the creation order, and that the list is complete
  after 10 seconds. SF-FLOWS-1 proves them under load.
- **The guard and the merge proof:** correct. A merge call with no answer is
  Not known, and the factory never sends it twice blind.
- **The bootstrap:** good.
- **The workers:** no start script (SF-WORKTYPE-SCRIPTS-1) and no time limit
  (Q1.5).
- **The app:** an honest snapshot.

| Finding | Impact | Mark | What happened |
|---|---|---|---|
| Q4.1 The settings file holds spend limits (`routineRunsPerHour: 20`), and no code reads them. The coordinator should count its own claims of the last hour on the lock issue, and do nothing at the limit. | Medium | Build now | Filed: SF-SPEND-LIMIT-1. |

## Q5. Setup

| Finding | Impact | Mark | What happened |
|---|---|---|---|
| Q5.1 The bootstrap with no `-AcceptUnproven` stops for every kind of owner. The owner must know inner keys such as `routines-coordinator`. Add a `-Tools` parameter (`claude`, `copilot` or `both`), which accepts the measured choices and names each as not proven. | Medium | Build now | Goes to the bootstrap's branch today. |
| Q5.2 After the bootstrap, 11 actions remain for a Claude owner and 10 for a Copilot owner (`BootstrapPlan.ps1`, lines 464 to 519). 5 are hand edits of JSON. The bootstrap should make the control issue, write default trusted sources, and offer `Test-SfFactoryReady`. | Medium | Design | Decided in part: design section 14.6 names `Test-SfFactoryReady`. The rest goes to the bootstrap's branch today. |
| Q5.3 The bootstrap accepts a coordinator that is not built (the Azure Functions coordinator for a Copilot owner). | Medium | Design, schema | Decided: design section 14.7 (`not-built`). The bootstrap's branch changes the schema. |
| Q5.4 No step tells a new owner to make the coordinator. The routine form adds every connector by default. Add one Your actions line and a 12-line quick start. | Medium | After the coordinator merges | Filed: SF-QUICK-START-1. |

## Q6. Operational excellence

Good: independent review, mutation checks, the security pass, the boundary
and identifier gates, schemas with samples, the ledger, and 61 CI runs (55
passed, 6 replaced by a newer run, none failed).

| Finding | Impact | Mark | What happened |
|---|---|---|---|
| Q6.1 The factory has no release practice (Q1.7). | | Design | Decided: design section 14.8. Filed: SF-FACTORY-RELEASES-1. |
| Q6.2 CI tests on Linux only. A Windows runner costs $0.010 a minute, and Linux $0.006 (https://docs.github.com/en/billing/concepts/product-billing/github-actions). | | Owner | Owner action 9. Filed: SF-CI-WINDOWS-1. |
| Q6.3 A new work type needs code edits in four places (the tool need, the agent file map, the settings problem set and the `mergeCall` list). The coordinator entry point names one coordinator key and never reads the registry. | | Build now, schema | Filed: SF-CATALOGUE-NEEDS-1. |
| Q6.4 Two product names are out of date. Claude's page says "scheduled tasks, formerly routines". GitHub says "Copilot cloud agent" (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api). | | | Filed: SF-PRODUCT-NAMES-1. |
| Q6.5 Each test file takes about 13 seconds to start on Windows. | Low | | Filed: SF-TEST-SPEED-1. |

## Q7. Sharing

| Finding | Impact | Mark | What happened |
|---|---|---|---|
| Q7.1 The repository is private, with no licence, no `SECURITY.md` and no `CONTRIBUTING.md`. A public repository also gets branch protection with no paid plan. | High | Owner | Owner action 6. Filed: SF-SHARING-FILES-1. |
| Q7.2 The coordinator and the trust of the factory are tied to one person. One identity fills the coordinator, the reviewer and the security reviewer. A team needs a coordinator identity that is not a person: the factory's GitHub App. | Medium | Design | Filed: SF-COORDINATOR-IDENTITY-1. SF-VERDICT-SOURCE-1 covers the reviewers. |
| Q7.3 The registry is the right place for mixed tools. Keep it. | | | No change. |

## Q8. Portability: GitHub Actions as the coordinator host

Not measured. The facts the review read. The build session read each GitHub
page again on 2026-11-29, and two corrections from that read are marked.

- `issues` (labeled, unlabeled), `issue_comment` and `workflow_run` start a
  workflow. Each run uses the workflow file of the default branch, so a job
  branch cannot change the coordinator
  (https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows).
- A `schedule` runs at most every 5 minutes, and a run can start late. GitHub
  disables it after 60 days with no activity in a public repository.
- A concurrency group lets one run go and keeps one pending. A newer pending
  run replaces the older one. `queue: max` keeps up to 100 pending. GitHub
  does not promise the order
  (https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency).
  This can replace the comment lock.
- An event made with `GITHUB_TOKEN` starts no new run, except
  `workflow_dispatch`, `repository_dispatch`, and a pull request it opens
  (that pull request's runs wait for approval)
  (https://docs.github.com/en/actions/concepts/security/github_token).
- A trap: work done with `GITHUB_TOKEN` does not start CI as usual. Use a
  GitHub App installation token, or start the CI by a dispatch.
  Correction from the read again: a pull request opened with `GITHUB_TOKEN`
  gets runs that wait for an approval (the `GITHUB_TOKEN` page above); a
  commit or merge pushed with it starts no workflow
  (https://code.claude.com/docs/en/github-actions.md).
- Any user with write access can read every repository secret
  (https://docs.github.com/en/actions/reference/security/secure-use). An
  environment secret on a private repository needs GitHub Pro, Team or
  Enterprise; correction from the read again: required reviewers work only
  in a public repository
  (https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments).
  So an unattended merge on a private repository on GitHub Free is not safe
  by this path. The owner's merge command stays for that case.
- `gh` on GitHub-hosted runners: not verified. The runners page does not say
  it.
- Cost: a public repository pays nothing for standard runners. A private
  repository on GitHub Free includes $12 a month of use; a Linux 2-core
  runner costs $0.006 a minute
  (https://docs.github.com/en/billing/concepts/product-billing/github-actions).
- `GITHUB_TOKEN` has 1,000 requests an hour for each repository; a GitHub
  App installation has at least 5,000
  (https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api).
- A Copilot assignment needs a user token; an installation token does not
  work.
- Copilot CLI runs in GitHub Actions with `copilot-requests: write`, when
  the organization's policy allows it
  (https://docs.github.com/en/copilot/how-tos/copilot-cli/use-copilot-cli-in-actions).
- The Claude Code GitHub Action signs in with `CLAUDE_CODE_OAUTH_TOKEN` or an
  API key (https://code.claude.com/docs/en/github-actions.md).

Design rule 3 and "Rejected as coordinator" refused a runner. The reason was
that the first target used no GitHub-hosted runners. The review proposed:
"The target's own CI runners run only CI. A GitHub-hosted runner may run the
coordinator, in its own workflow."

What happened: decided, design rule 3 and section 14.5. Filed:
SF-ACTIONS-HOST-1, with the five sandbox probes.

## Q9. The install and the app's home

The facts the review read:

- **Windows.** SmartScreen warns on a program file with no signature, and on
  a signed one until it has a reputation. An EV certificate no longer skips
  the warning. Only the Microsoft Store gives no warning. Artifact Signing
  costs about $9.99 a month, an OV certificate $150 to $300 a year with a
  hardware key, and an EV certificate $400 or more
  (https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation,
  https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options).
  Microsoft says that an AI agent must not make, export or commit release
  certificates or signing credentials. Smart App Control blocks unsigned
  files on Windows 11; for PowerShell scripts this is not verified.
- **macOS.** A notarized app is required by default
  (https://support.apple.com/en-us/102445). A Developer ID needs the account
  holder, at 99 USD a year.
- **PowerShell.** `RemoteSigned` asks no signature for a local script that
  did not come from the internet; macOS and Linux run `Unrestricted`
  (https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies).
  Measured on the build PC: the policy is `RemoteSigned`, a cloned file has
  no zone mark, and the tools run.
- **PowerShell Gallery.** `Install-PSResource` installs for one user with no
  elevation, and has `-TrustRepository` and, on Windows,
  `-AuthenticodeCheck`
  (https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.psresourceget/install-psresource).
  The zone mark of a file from the PowerShell Gallery is not verified.
- Artifact attestations prove where a file was built. They do not remove a
  SmartScreen or Gatekeeper warning.
- **The Claude artifact.** A page's fetch reaches only its own origin and
  Google Fonts. Live data comes only through the viewer's connectors. A
  person with no Claude account has no control panel. That an artifact
  installs as a desktop app is not verified.
- A private GitHub Pages site needs GitHub Enterprise Cloud
  (https://docs.github.com/en/pages/getting-started-with-github-pages/changing-the-visibility-of-your-github-pages-site),
  so the review refused it: without that plan, a Pages site is public. Azure Static Web Apps needs Azure, which fails "no Azure".

The recommendation: one PowerShell Gallery module (`Install-PSResource
SoftwareFactory`) that gives the bootstrap, the readiness check, the merge
command, the coordinator entry point and a new `Start-SfApp`, which serves
`src/app` on 127.0.0.1. The Claude artifact stays a second home. The owner's
actions go through `gh` as the owner, so they count as the owner's; a label
from a Claude connector counts as another account's. The local server needs
a security design first. The owner makes the PowerShell Gallery account and
key. The proof is a clean Windows 11 PC, a Mac and an Ubuntu PC, with no
dialog except the package manager's own.

What happened: decided, design section 14.6. Filed: SF-GALLERY-PUBLISH-1
and SF-INSTALL-CLEAN-PC-1. Owner action 8. The local app server's branch
builds `Start-SfApp` today (SF-APP-ANY-1).

## The layers, for each kind of team

| Layer | Anthropic path | Microsoft-only path | Built | Measured | Missing |
|---|---|---|---|---|---|
| Coordinator | a routine that runs `Invoke-SfCoordinatorRun` | the Azure Functions app (design); a GitHub Actions workflow (decided, to prove) | the routine, in part (Ready to Building only); the others no | routine probes 1, 2, 4b and 5 passed; the merge call failed | the step input reads, opening the pull request, the guard join, the CI wake, the worker wake, intake and routing; for Microsoft-only, any coordinator |
| Builder | Claude Code on the PC; a routine as cloud builder | Copilot cloud agent; Copilot CLI | no start, status or stop scripts (filed: SF-WORKTYPE-SCRIPTS-1) | cloud builder 3.5 minutes, merged; Copilot agent 3 minutes 32 seconds; Copilot CLI 11 minutes and 12.83 AI credits, merged | the scripts, a time limit, a user token for a Copilot assignment |
| Reviewer | the Claude reviewer on the PC; a routine reviewer | Copilot code review; Copilot CLI | templates only, no record writer (filed: SF-RECORD-WRITE-1, SF-REVIEW-BAKEOFF-1) | the routine found 12 of 12 planted defects and invented none; Copilot not measured | the record line, a provable source, the Copilot bake-off |
| Security reviewer | Claude on the PC | Copilot CLI with the security-review skill | a template, which says SHIP where the guard needs CLEAN (filed: SF-RECORD-WRITE-1) | no | for Microsoft-only, a risky job waits for the owner |
| Decider | a routine; the Claude API | Copilot CLI | no parser, no coordinator call | routine 5 of 5; Copilot CLI 5 of 5, 13.77 credits | the parser; where Copilot CLI runs when the PC is off |
| Merge call | a routine (refused); the owner's merge command | the same merge command; the Azure Functions app | the merge command | merged a job in `factory-sandbox` on 2026-11-29 | a merge with no person and no Azure |
| App | the Claude artifact, from a snapshot | the same page in a browser | a first slice that only reads | in a browser | a home with no Claude, a live source, the owner's actions |
