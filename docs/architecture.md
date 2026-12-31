# Software Factory: architecture as built

This document shows what is built on `main` on 2026-12-04: each part, where it runs, what it reads and what it writes.
It is for a developer who works on the factory, and for an owner who wants a real picture.
[The design](design.md) is the plan and the authority. It says why each part is as it is, and what comes next.
If this document and the design do not agree, the design wins, and this document has a defect.

## Contents

1. [The parts at a glance](#1-the-parts-at-a-glance)
2. [How a job moves through the code](#2-how-a-job-moves-through-the-code)
3. [Each part](#3-each-part)
4. [Where state lives, and the external call boundary](#4-where-state-lives-and-the-external-call-boundary)
5. [The security model](#5-the-security-model)
6. [The technology, and its trade-offs](#6-the-technology-and-its-trade-offs)
7. [What is not built yet](#7-what-is-not-built-yet)

## 1. The parts at a glance

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/architecture/system-dark.svg">
  <img alt="Where each part of the Software Factory runs, and what reads and writes what. Four areas. The owner's PC has PowerShell 7, and gh signed in as the owner. It holds the SoftwareFactory module with the guard, the install, the merge command, and the control panel on 127.0.0.1. GitHub, the target repository, holds the state of each job. It holds the job tickets: issues with labels, a status comment and records. It holds the Factory control issue with the label factory:paused, and the lock issue with claim and release comments. It holds the job branches, the pull requests, and the CI workflow, whose last job is CI result. It holds the factory files on main: .factory/settings.json and .factory/work-types.json. The coordinator host is one of two, and the work-type registry turns one on. Both are to prove. One is a Claude Code cloud scheduled task with the comment lock. The other is a GitHub Actions workflow in the target, with a concurrency group as its lock. Both run Invoke-SfCoordinatorRun, with the step table and routing. The workers read and write only GitHub. One is Claude Code in Anthropic's cloud, with the builder, the reviewer and the security reviewer. It is to prove. One is Claude Code on the PC, with the builder agent. It is a choice of the owner. GitHub Copilot cloud agent, a builder, is to prove. GitHub Copilot code review, a reviewer, is to prove. The arrows. 1: The install reads the target, makes the factory labels and the Factory control issue, and opens one pull request. 2: The merge command reads the merge proof and runs the guard. On an allow, it merges at the checked commit. 3: The control panel reads the job tickets, pull requests, CI results and factory files. Its one write is the pause label. 4: An issue event or a comment starts one coordinator run. The cloud scheduled task also runs once an hour. 5: The coordinator writes labels, the status comment, start records and lock comments. The last reviewer's session opens the pull request. Else the cloud scheduled task opens it. No probe measured that. 6: A builder reads its start record, pushes the branch, then writes its end record. A reviewer writes a verdict comment. 7: No factory code starts GitHub Copilot cloud agent or GitHub Copilot code review yet. Each one is to prove. A solid line is built on main. A dashed line is to prove: no code starts it, or no probe measured it." src="images/architecture/system-light.svg" width="960">
</picture>

The factory has four places.

- **The owner's PC.** It holds the SoftwareFactory module, a PowerShell 7 module.
  The owner runs the install, the merge command and the control panel from it.
  Each of them calls GitHub through `gh`, signed in as the owner.
- **GitHub, the target repository.** It holds all the state of each job: issues, labels, comments, branches, pull requests and CI runs.
  The factory keeps no state on the PC.
- **The coordinator host.** One host is on for each target, and the work-type registry says which.
  Both hosts are `to-prove` in the catalogue, and a new install sets only the GitHub Actions workflow on. No job has gone from intake to merged on either one ([SF-FLOWS-1](backlog/sf-flows-1-end-to-end-flows.md)).
  The first end-to-end run uses the GitHub Actions workflow (decided 2026-12-16 by the owner, [design section 14.5](design.md)). [SF-FIRST-RUN-LIST-1](backlog/sf-first-run-list-1-one-ranked-list-of-what-the-first-run-needs.md) holds the items that the run needs.
  The Claude Code cloud scheduled task (formerly routine) clones the factory repository at each run.
  The GitHub Actions workflow runs a pinned copy of the module from `.factory/module/` in the target.
  Both hosts run one entry point, `Invoke-SfCoordinatorRun`.
  The cloud scheduled task also runs once an hour. The GitHub Actions workflow has no schedule, and the install only offers one in Your actions.
- **The workers.** The coordinator starts a worker with a start record, a comment on the job ticket.
  For a work type in Anthropic's cloud, the coordinator then adds the label `start:<kind>`. It removes the label when a run claimed the worker.
  That label event starts the work type's own cloud scheduled task, which runs `Invoke-SfCloudWorkerStart` ([SF-WORKER-START-CLOUD-1](backlog/sf-worker-start-cloud-1-the-cloud-scheduled-task-of-a-cloud-work-type.md)).
  This start ran once in the sandbox, and it is not proven end to end ([SF-FLOWS-1](backlog/sf-flows-1-end-to-end-flows.md)).
  On the PC, `Invoke-SfPcWorkerRun` reads the start records of the PC work types and runs their scripts ([SF-WORKER-START-PC-1](backlog/sf-worker-start-pc-1-the-pc-command-and-the-scripts-of-the-pc-work-types.md)).
  The owner's task on the PC, or the owner, runs that command. A Claude Code builder on the PC pushed a branch in the sandbox. The stop and the GitHub Copilot CLI builder are to prove ([SF-PC-WORKER-SANDBOX-1](backlog/sf-pc-worker-sandbox-1-the-pc-command-starts-a-builder-by-hand-in-the-sandbox.md)).
  No factory code starts Claude Code on a GitHub-hosted runner yet ([SF-ACTION-BUILDER-1](backlog/sf-action-builder-1-the-claude-code-github-action-builder.md)).
  The builder agent that the install writes reads its start record, pushes the branch, and posts the end record.
  The reviewer agent posts its report as one comment, its record. The first line is `Verdict: SHIP` or `Verdict: FIX FIRST`.
  The security reviewer agent writes `Verdict: CLEAN` or `Verdict: FIX FIRST`.
  Each report has a table of the changed files, with what the reviewer read of each. The review has a table of the claims too. `Publish-SfReviewRecord` compares the first table with GitHub's list of the changed files. It refuses a report that leaves out a file. After one correction it posts a report with `FIX FIRST` also with a wrong table, so no finding is lost. A report that passes with a wrong table is never a record ([design section 5](design.md#5-the-factory-coordinator), What a reviewer read).
  The last line of each record is the record line that the start record gives. The reviewer writes no end record after it.
  The coordinator reads a reviewer as finished when its record is on its start commit ([design section 5](design.md#5-the-factory-coordinator), Who writes each record).
  No reviewer posted a record in a run yet ([SF-FLOWS-1](backlog/sf-flows-1-end-to-end-flows.md)).

The GitHub Copilot cloud agent (formerly Copilot coding agent) and GitHub Copilot code review are choices in the registry.
A factory workflow of the target assigns a job to the GitHub Copilot cloud agent with the owner's fine-grained token. It is built and not proven ([SF-COPILOT-AGENT-START-NO-PC-1](backlog/sf-copilot-agent-start-no-pc-1-the-copilot-cloud-agent-starts-with-no-pc.md), [SF-COPILOT-AGENT-START-TOKEN-PROBE-1](backlog/sf-copilot-agent-start-token-probe-1-a-fine-grained-token-starts-the-copilot-cloud-agent-from-a-workflow.md)).
No factory code asks GitHub Copilot code review for a review yet.
[SF-COPILOT-AGENT-1](backlog/sf-copilot-agent-1-copilot-coding-agent.md) and [SF-REVIEW-BAKEOFF-1](backlog/sf-review-bakeoff-1-where-reviewers-run.md) prove them.

## 2. How a job moves through the code

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/architecture/job-flow-dark.svg">
  <img alt="How a job moves through the code. Each coordinator run reads the job fresh from GitHub, asks the step table, Get-SfNextStep, for one step, and does it. The states, each a label on the job ticket, in order: To sort, Ready, Building, Review, CI and Merged. Below them is Waits for the owner, the label factory:needs-owner, which goes beside the state label of a job at To sort, Ready, Building, Review or CI. The moves. 1: When the decider says eligible and each job fact is known, the coordinator moves the job to Ready. The decider is not proven yet, so today the owner moves it. 2: Routing chooses the work type of a job with no worker label, and writes that label. The job stays at Ready. 3: If a builder of the work type has room, and the factory is not paused, the coordinator starts the builder. 4: When the builder's end record says finished, the coordinator starts the reviewer. A risk label adds the security reviewer. If the branch changes a risky path, the coordinator first writes the risk label. 5: SHIP on the head commit moves the job to CI. The last reviewer's session opens the pull request, or the cloud scheduled task. 6: A FIX FIRST verdict sends the job back to the builder, in the next round. A fix in round 3 waits for the owner. 7: A failed CI result sends the job back to the builder, in the same round. 8: With the default merge call setting, the owner runs the merge command. The guard checks the head commit again. 9: The coordinator makes no merge call yet. It records a merge that GitHub shows, with SHIP and CI result passed. 10: The owner flag goes beside the state after a fix in round 3, a failed step or a Not known fact." src="images/architecture/job-flow-light.svg" width="960">
</picture>

These moves are parts of the three loops of the design ([design section 3b](design.md#3b-the-three-loops)).

- Moves 3, 6 and 7 are the inner loop: the builder, and the two ways back to the builder.
- Moves 4, 5, 8 and 9 are the seam: the reviewers, `CI result`, the guard and the merge.
- The outer loop and the memory loop start after the merge. Neither is built, so no picture of this document shows them.
- No person reads code at the seam. The owner runs the merge command today, and reads no code for it.

One coordinator run does these things for one job:

1. It reads the job fresh from GitHub (`Read-SfCoordinatorJob`).
2. It gives that read to the step table (`Get-SfNextStep`), which returns one step: a wait, or a list of actions.
3. It does each action through the boundary (`Invoke-SfCoordinatorAction`): labels first, then the worker start or the pull request, then the status comment.
4. It reads the job again and repeats, at most 5 steps for one job in one run.

"The coordinator starts a worker" means one thing in the code today: it posts the start record, a comment on the job ticket.
For a work type in Anthropic's cloud, it removes an old `start:<kind>` label first, and adds the label after the start record.
The label comes off when a run claimed the worker or the worker ended, and the coordinator tries this before it adds another label ([design section 7](design.md)).
The label only makes an event. The cloud worker task reads the start record, never the label, as the start.

| Move | The code that decides it | The code that does it |
|---|---|---|
| An item file to To sort | `Get-SfIntakeCandidates` and `Get-SfIntakeItemDecision`: an OPEN item file that no job ticket names ([SF-INTAKE-1](backlog/sf-intake-1-intake-makes-a-job-ticket-for-each-item-file.md)) | The coordinator, in the run with no issue, makes the job ticket with `factory:to-sort` (`Invoke-SfCoordinatorIntake`) |
| To sort to Ready | `Get-SfJobFactsWrite`: the trusted answer of the decider says eligible, and every job fact is on the job ticket or not needed ([SF-INTAKE-READY-1](backlog/sf-intake-ready-1-the-intake-answer-moves-a-job-to-ready.md)) | The coordinator adds the label Ready, removes the label To sort, and writes the status comment. Any other answer waits for the owner, who can set the label Ready by hand |
| Ready, no worker label | `Get-SfJobRouting` and `Select-SfWorkType` | The coordinator writes `worker:<type>` |
| Ready to Building | `Get-SfNextStep`: builder room, pause off | The coordinator writes labels and the builder's start record. For a cloud work type, it then adds the label `start:builder` |
| Building to Review | `Get-SfNextStep`: the builder's end record says finished | The coordinator starts the reviewer, and the security reviewer for a `risk:` label. First, `Get-SfBranchRisk` reads the changed files of the branch. The coordinator writes `risk:risky` when one is on a risky path and the job has no `risk:` label. A branch with 300 files or more waits for the owner, and no reviewer starts. |
| Review to CI | `Get-SfNextStep`: SHIP on the head commit | The session of the last reviewer opens the pull request with `Open-SfJobPullRequest`, after its record. The coordinator writes the CI label. With no pull request, the coordinator as a cloud scheduled task opens it (no probe measured this). On the GitHub Actions host the job waits 15 minutes for that session, and then for the owner, who opens it ([design section 14.5](design.md#145-the-coordinator-host-is-a-choice-in-the-registry)) |
| Review to Building | `Get-SfNextStep`: FIX FIRST, round plus 1 | The coordinator starts the builder with the findings. A job with a `risk:` label whose builder does not run on the PC or in Anthropic's cloud waits for the owner, at this and every builder start (`Get-SfRiskyBuilderPlaceWords`) |
| CI to Building | `Get-SfNextStep`: `CI result` failed | The coordinator starts the builder, in the same round |
| CI, guard asked | The guard, `Test-SfMergeAllowed`, on a fresh merge proof | The coordinator writes the guard's answer in the status comment |
| CI to Merged | The guard again, at the merge command, on the head commit | With `mergeCall` `owner-command` or `not-decided`, the owner's merge command makes the merge call |
| CI to Merged, merged by another hand | `Get-SfNextStep`: the pull request is merged, with SHIP and a passed `CI result` on its head | The coordinator writes the Merged label and the status comment |

At CI, the coordinator asks the guard when `CI result` passed, main is merged in and the review said SHIP, all on the head commit.

- `Resolve-SfCoordinatorGuardStep` calls `Get-SfCoordinatorGuardDecision`. That function builds the merge proof with the merge proof writer (`Get-SfMergeProofJson`) and gives it to the guard, `Test-SfMergeAllowed`.
- The decision counts only in that run. Each run asks the guard again.
- A refusal with a Not known check makes the job wait for the owner. A plain refusal makes the job wait at CI.
- On an allow, the job stays at CI, and what follows depends on `mergeCall` in the settings file:
  - `owner-command` or `not-decided` (the default): the status comment names the commit and the exact merge command for the owner, in the reason and in the field `ownerMerge`. With `factoryMergesByItself` false, the coordinator adds the label `ready-to-merge`;
  - `merge-workflow`, with `factoryMergesByItself` true: the GitHub Actions coordinator asks the merge workflow of the target to run the merge command. It is built and not measured ([SF-MERGE-WORKFLOW-1](backlog/sf-merge-workflow-1-the-merge-workflow-holds-the-merge-app-token.md)). With the cloud scheduled task, the owner runs the merge command;
  - `azure-functions`: the job waits at CI for the Azure Functions app, which is not built;
  - `coordinator-routine`: the job waits for the owner, and the reason tells the owner to set `owner-command`.
- The coordinator never makes the merge call. If the step table gives the merge action, the coordinator stops the step.
- `CoordinatorNoMerge.Tests.ps1` fails when a code path of the coordinator can reach the merge call. It is a static check, with limits ([SF-GATE-LIMITS-1](backlog/sf-gate-limits-1-the-merge-call-gate-is-a-static-check.md)).

The app's Your actions lists a job that the guard allowed, with the merge command ([SF-READY-TO-MERGE-1](backlog/sf-ready-to-merge-1-your-actions-lists-a-job-the-guard-allowed.md)).
It reads the field `ownerMerge`, never the label. `Get-SfReadyLabelChange` decides when the label `ready-to-merge` comes and goes ([design section 4](design.md#4-a-job-ticket)). No merge reads the field or the label.

**What still blocks each move.** Each move above is built, and each line below is an open item that can stop it.

| Move | Open items that block it, or that it waits on |
|---|---|
| An item file to To sort | Intake runs only in the run with no issue (a finished CI run, the hourly run or a dispatch) and when the pause ends, and no `push` starts it: [SF-INTAKE-TRIGGER-1](backlog/sf-intake-trigger-1-a-new-item-file-waits-for-the-run-with-no-issue.md). No sandbox run: [SF-INTAKE-SANDBOX-1](backlog/sf-intake-sandbox-1-intake-runs-in-the-sandbox.md). A DONE item file with no job ticket is read again in each run: [SF-INTAKE-CLOSED-READS-1](backlog/sf-intake-closed-reads-1-a-closed-item-file-with-no-job-ticket-is-read-in-each-run.md) |
| To sort to Ready | The decider workflow is built, and no sandbox run proved it. Until the owner sets it up and accepts it, the job waits for the owner: [SF-DECIDER-SANDBOX-1](backlog/sf-decider-sandbox-1-a-sandbox-job-is-sorted-by-the-decider.md) |
| Routing | The coordinator writes the job fact labels at To sort, but the decider is not proven, so the job waits for the owner until the owner accepts it: [SF-DECIDER-1](backlog/sf-decider-1-the-decider.md). On the GitHub Actions host, a job that the decider never answers waits for the next event: [SF-DECIDER-NO-ANSWER-RUN-1](backlog/sf-decider-no-answer-run-1-a-job-that-the-decider-never-answers-gets-no-run.md). No sandbox run measured the decider workflow: [SF-DECIDER-SANDBOX-1](backlog/sf-decider-sandbox-1-a-sandbox-job-is-sorted-by-the-decider.md). On the GitHub Actions host, a run that stops between the owner flag and the status comment leaves no reason until the owner acts: [SF-OWNER-FLAG-NO-RUN-1](backlog/sf-owner-flag-no-run-1-a-job-with-the-owner-flag-and-no-reason-gets-no-run.md). The check of a work type label does not read the setting `complexity` or the `scope:` label: [SF-ROUTE-PIN-PLACES-1](backlog/sf-route-pin-places-1-a-work-type-label-set-by-hand-passes-the-complexity-setting.md). |
| Ready to Building | On the PC, the stop of a worker and the GitHub Copilot CLI builder are not proven: [SF-PC-WORKER-SANDBOX-1](backlog/sf-pc-worker-sandbox-1-the-pc-command-starts-a-builder-by-hand-in-the-sandbox.md). The start of the GitHub Copilot cloud agent is not proven: [SF-COPILOT-AGENT-START-NO-PC-1](backlog/sf-copilot-agent-start-no-pc-1-the-copilot-cloud-agent-starts-with-no-pc.md). The cloud worker start ran once in the sandbox, and its test tools are not proven in a live run: [SF-CLOUD-TEST-TOOLS-1](backlog/sf-cloud-test-tools-1-a-cloud-worker-gets-pester-and-psscriptanalyzer-from-pinned-files.md). Two runs can pass a builder limit: [SF-LIMIT-RACE-1](backlog/sf-limit-race-1-two-runs-can-pass-a-builder-limit.md) |
| Building to Review | Nothing wakes the coordinator when a worker ends: [SF-WAKE-LABEL-1](backlog/sf-wake-label-1-every-worker-ends-with-a-wake-label.md). A failed builder that pushed nothing gets no new start: [SF-FAILED-BUILDER-RESTART-1](backlog/sf-failed-builder-restart-1-the-owner-starts-a-failed-builder-again.md). A GitHub Copilot cloud agent's end record does not count: [SF-BUILDER-SOURCE-1](backlog/sf-builder-source-1-a-builder-end-record-has-its-own-trusted-source.md). A branch with 300 changed files or more waits for the owner: [SF-BRANCH-RISK-LARGE-1](backlog/sf-branch-risk-large-1-a-branch-with-300-changed-files-waits-for-the-owner.md). The reviewers do not wait for CI: the pull request opens after the review ([design section 14.5](design.md#145-the-coordinator-host-is-a-choice-in-the-registry)) |
| Review to CI | A reviewer on the PC posts with no GitHub App, so its record does not match the trusted source that the install writes. The install's report and the readiness check say so. The Claude reviews run in Anthropic's cloud (decided 2026-12-30). The rest is [SF-REVIEWERS-OFF-PC-1](backlog/sf-reviewers-off-pc-1-the-reviewers-move-off-the-owners-pc.md). No reviewer posts as its own GitHub App yet: [SF-REVIEWER-APP-1](backlog/sf-reviewer-app-1-the-reviewer-posts-as-its-own-github-app.md). A reviewer with no verdict never ends: [SF-REVIEWER-END-RECORD-1](backlog/sf-reviewer-end-record-1-the-reviewer-templates-name-the-end-record.md). The layer-2 scan record has no fixed form: [SF-SCAN-RECORD-1](backlog/sf-scan-record-1-security-pass-and-scan-records.md). Opening the pull request is not measured on the cloud scheduled task: [SF-PR-OPEN-ROUTINE-1](backlog/sf-pr-open-routine-1-a-cloud-scheduled-task-opens-the-pull-request.md). On the GitHub Actions host, the pull request of a reviewer's session is not measured: [SF-ACTIONS-HOST-PR-SANDBOX-1](backlog/sf-actions-host-pr-sandbox-1-a-cloud-builders-pull-request-in-the-public-sandbox.md). There, when that session stopped first, the owner opens it: [SF-PR-OPEN-RECOVERY-1](backlog/sf-pr-open-recovery-1-the-owner-opens-a-pull-request-that-no-session-opened.md) |
| CI to Building | No limit on CI failures: [SF-CI-FAIL-LIMIT-1](backlog/sf-ci-fail-limit-1-ci-failures-have-a-limit.md). The `CI result` job does not wake the coordinator: [SF-BOOTSTRAP-CI-WAKE-1](backlog/sf-bootstrap-ci-wake-1-the-ci-result-job-wakes-the-coordinator.md) |
| CI, guard asked | A job ticket that the owner opens by hand and that names no item file gives a Not known version, and the guard refuses. The proof costs 20 reads or more in each run: [SF-GUARD-READ-COST-1](backlog/sf-guard-read-cost-1-the-guard-question-in-every-run.md). |
| CI to Merged | The merge command takes no lock: [SF-MERGE-COMMAND-LOCK-1](backlog/sf-merge-command-lock-1-the-merge-command-takes-the-coordinator-lock.md). Its HTTP 409 path is not measured: [SF-MERGE-COMMAND-409-1](backlog/sf-merge-command-409-1-the-merge-command-meets-a-moved-head.md). The coordinator's own merge call: [SF-COORDINATOR-MERGE-1](backlog/sf-coordinator-merge-1-the-coordinator-makes-the-merge-call.md) |

## 3. Each part

Each part below says what it is, where its code is, what it reads, what it writes, and how it is tested.

### 3.1 The module and its layout

The module is `src/SoftwareFactory`.
The loader [`SoftwareFactory.psm1`](../src/SoftwareFactory/SoftwareFactory.psm1) loads every `.ps1` file under `Private/` and `Public/`.
It refuses a function name that two files define, and it exports only the functions of `Public/`.
It parses each file once.
A file that holds only plain functions cannot change another function, so the loader only compares names.
For a file that runs code when it loads, the loader lists the functions before and after the file.
If a file replaces or removes a function of an earlier file, the loader refuses the file.
The manifest [`SoftwareFactory.psd1`](../src/SoftwareFactory/SoftwareFactory.psd1) lists the same exported functions.

| Folder | What it holds |
|---|---|
| `Public/` | The exported cmdlets. The owner or a host runs: `Invoke-SfBootstrap`, `Test-SfFactoryReady`, `Invoke-SfCoordinatorRun`, `Invoke-SfCloudWorkerStart`, `Invoke-SfPcWorkerRun`, `Invoke-SfJobMerge`, `Start-SfApp`. A script or a workflow of the factory runs: `Invoke-SfPcWorkerScript`, `Invoke-SfCopilotAgentStart`, `Invoke-SfCopilotAgentScript`, `Test-SfCopilotStartSender`, `Test-SfMergeJobStart`, `Test-SfDeciderJobStart`, `Initialize-SfDeciderAnswer`, `Read-SfDeciderAnswer`, `Publish-SfDeciderAnswer`. A worker runs `Get-SfWorkerJobText`, which prints its task. A Claude cloud reviewer runs `Publish-SfReviewRecord`, which posts its record. Then it runs `Open-SfJobPullRequest`, which opens the job's pull request when the review is complete. No workflow runs `Invoke-SfTestRecordRun` and `Publish-SfTestRecord` yet ([SF-TEST-RECORD-WORKFLOW-1](backlog/sf-test-record-workflow-1-the-bootstrap-writes-the-test-record-workflow.md)). The rules and the readers: `Test-SfMergeAllowed`, `Read-SfTargetSettings`, `Test-SfRiskyPath`, `Get-SfCoordinatorSettingsProblem` |
| `Private/external/` | Every call that leaves the process: `gh`, `git`, the local listener of the control panel, the run of a worker script (section 4) |
| `Private/guard/` | The guard: pure rules on one merge proof |
| `Private/mergeproof/` | `New-SfMergeProof`: turns the GitHub answers into the merge proof |
| `Private/mergecommand/` | The plan of the merge command: what to merge, then which labels and status comment |
| `Private/steps/` | The step table, the label reader, the status comment and what "done" means |
| `Private/coordinator/` | The coordinator run, the job reader, the lock and the host check |
| `Private/registry/` | The work-type registry reader, the role check, routing, the script check and the model family of a work type |
| `Private/layout/` | Where the files of the module are, and the one check of a JSON text against a schema |
| `Private/settings/` | The settings file reader, the path pattern and the trusted-source check |
| `Private/bootstrap/` | The install plan, the CI result job, the coordinator workflow, the readiness check |
| `Private/app/` | The local server of the control panel and the app snapshot |
| `Private/retry/` | The retry rule for GitHub calls (design section 14.1) |
| `Private/workers/` | The worker script contract, and the rules of a worker start in Anthropic's cloud, on the PC and for the GitHub Copilot cloud agent |
| `Private/intake/` | Which item files get a job ticket |
| `Private/github/` | The rule for a GitHub list with pages |
| `Private/testrecord/` | The two test runs, their verdict and the test record |
| `Templates/bootstrap/` | The files the install copies: agent definitions, the backlog README, the coordinator workflow, the work-type catalogue, and the start, status and stop scripts of each work type that has templates |

The tools in `tools/` are thin scripts over the module: `Install-SfFactory.ps1`, `Merge-SfJob.ps1`, `Export-SfAppSnapshot.ps1`, and the developer tools.

Tests: [`Module.Tests.ps1`](../tests/unit/Module.Tests.ps1) and [`ModulePackage.Tests.ps1`](../tests/unit/ModulePackage.Tests.ps1).

### 3.2 The guard and the merge proof

The guard is tested code that decides every merge by rules ([design section 5, Merging](design.md#merging)).
No model output can open it.

- **Code.** [`Public/Test-SfMergeAllowed.ps1`](../src/SoftwareFactory/Public/Test-SfMergeAllowed.ps1) is the entry point. [`Private/guard/`](../src/SoftwareFactory/Private/guard/) holds `Get-SfGuardDecision` and its helpers. [`Private/mergeproof/New-SfMergeProof.ps1`](../src/SoftwareFactory/Private/mergeproof/New-SfMergeProof.ps1) builds the proof.
- **Reads.** One merge proof as JSON (schema `merge-proof`). [`Private/external/MergeProofGitHub.ps1`](../src/SoftwareFactory/Private/external/MergeProofGitHub.ps1) reads its parts from GitHub with GET calls, every list to its last page. For an action of the repository that the CI workflow calls, it reads the commit, the git tree of each folder on the path of the action, each `.gitattributes` file in these folders and the action file, each one time for one proof.
- **Writes.** One guard decision as JSON (schema `guard-decision`): allow or refuse, the head commit, and one reason for each check that refuses or is Not known. An allow has no reasons.
- **The checks, each for the exact head commit:**
  - `CI result` passed, from GitHub Actions in the CI workflow of main;
  - the `CI result` job needs every other job;
  - no job of the CI workflow has `continue-on-error`, on the job or on a step;
  - no reusable workflow and no action of the repository that the CI workflow calls has `continue-on-error`, and the guard can follow each such call. No link is on the path of such an action, and no `.gitattributes` file there can change its text ([`Private/bootstrap/ActionAttributes.ps1`](../src/SoftwareFactory/Private/bootstrap/ActionAttributes.ps1));
  - the `CI result` job is the factory's own: the same script, and no other key in the job or around it that can change its result;
  - the review says SHIP;
  - the review's gaming answer says `solves the problem`, only when main's settings file has `gamingCheck` true;
  - the security pass and the layer-2 scan record are there, when the settings file needs them;
  - main is merged in, and main is green;
  - a test record shows that the new test fails on the merge base and passes on the head, only when main's settings file has a `testRecord` section. The code that writes it is built (SF-TEST-RECORD-WRITER-1), but no workflow runs that code and no install has its GitHub App yet, so this check is off ([SF-TEST-RECORD-WORKFLOW-1](backlog/sf-test-record-workflow-1-the-bootstrap-writes-the-test-record-workflow.md), [SF-TEST-RECORD-APP-1](backlog/sf-test-record-app-1-the-test-record-github-app-and-its-environment.md));
  - the job does not wait for the owner;
  - the factory is not paused, and the release stop is off;
  - the item is in the version in work, or has no version.
- **Unknown.** A part of the proof that a read could not fill is null. The guard refuses it as Not known, never as a pass.
- **Tests.** [`Guard.Tests.ps1`](../tests/unit/Guard.Tests.ps1) and [`MergeProof.Tests.ps1`](../tests/unit/MergeProof.Tests.ps1). [`CiContinueOnError.Tests.ps1`](../tests/unit/CiContinueOnError.Tests.ps1) holds the forms that can hide `continue-on-error` in a workflow. [`CalledFiles.Tests.ps1`](../tests/unit/CalledFiles.Tests.ps1) holds the calls to other files of the repository. [`CiResultJob.Tests.ps1`](../tests/unit/CiResultJob.Tests.ps1) holds the forms of a `CI result` job that can pass when a job it needs fails. `tests/fixtures/merge-proof/` holds GitHub answers recorded in the sandbox. Each refusal of the guard got a mutation check when it was built (CLAUDE.md hard rule 12).
- **Attack list.** [`GuardAttacks.Tests.ps1`](../tests/unit/GuardAttacks.Tests.ps1) runs the real guard on each case of [`tests/fixtures/guard-attacks/attacks.json`](../tests/fixtures/guard-attacks/attacks.json): bad merge proofs, one at least for each check of the guard decision schema. Most cases change fields of a passing proof, some are the whole text of a proof, and one makes a check of the guard throw (SF-GUARD-ATTACK-TESTS-RAW-1). Each case must be refused with its check. The test fails when a check of the schema has no case (SF-GUARD-ATTACK-TESTS-1).

### 3.3 The coordinator and its lock

The coordinator moves each job one step at a time ([design section 5](design.md#5-the-factory-coordinator)).
It is the same code on both hosts. Both hosts are to prove. The GitHub Actions workflow opens no pull request (below).

The GitHub Actions workflow runs this line. The cloud scheduled task runs it with the default `-Lock comments`.

```powershell
Invoke-SfCoordinatorRun -Repository <owner>/<repo> -Issue <issue> -Lock none
```

- **Code.** [`Public/Invoke-SfCoordinatorRun.ps1`](../src/SoftwareFactory/Public/Invoke-SfCoordinatorRun.ps1) is the entry point. [`Private/coordinator/`](../src/SoftwareFactory/Private/coordinator/) holds the run, the job reader, the lock and the host check. [`Private/external/CoordinatorGitHub.ps1`](../src/SoftwareFactory/Private/external/CoordinatorGitHub.ps1) holds its GitHub calls.
- **How a run starts.** The Claude Code cloud scheduled task runs the fixed prompt [`src/routines/coordinator.prompt.md`](../src/routines/coordinator.prompt.md). When `command -v pwsh` finds no PowerShell, the prompt downloads one pinned PowerShell file and checks its hash. Then it runs the entry point. The GitHub Actions workflow runs the template [`factory-coordinator.yml`](../src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml), which the install copies into the target.
- **Who can start a run.** On the GitHub Actions host, the workflow skips its job for a stranger's comment and a stranger's new issue. No pull request event starts it. Other ways stay open, for example the finished CI run of a fork's pull request ([SF-STRANGER-RUNS-2](backlog/sf-stranger-runs-2-the-other-ways-a-stranger-starts-a-run.md)). The run steps no job for a comment of a bot that is no trusted source ([design section 14.5](design.md#145-the-coordinator-host-is-a-choice-in-the-registry), SF-STRANGER-RUNS-1). The cloud scheduled task has no such rule.
- **Which jobs.** A run for an issue steps that job. A run for the control issue does the same as a run with no issue when the pause is off (SF-PAUSE-WAKE-1). A run with no issue (`-Issue none`) does intake first, then reads the open issues and steps each job ticket at To sort, Ready, Building, Review or CI that does not wait for the owner (`Select-SfJobsToStep`). A read wait has no label, so the hourly run steps that job too. So it steps at To sort the job ticket that intake made in the same run ([SF-INTAKE-HOURLY-1](backlog/sf-intake-hourly-1-the-hourly-run-does-not-step-a-job-at-to-sort.md)).
- **Reads.**
  - the settings file and the registry, from the default branch;
  - the job ticket and every comment on it;
  - the branch `factory/job-<n>` and its pull requests;
  - the `CI result` runs of the head commit (the jobs of its workflow runs, SF-CI-RESULT-READ-1), and the compare of main and the head;
  - the pause on the Factory control issue;
  - for routing, the item file;
  - before each worker start, the start, status and stop script of its work type, from the default branch ([SF-WORKTYPE-SCRIPTS-GATE-1](backlog/sf-worktype-scripts-gate-1-the-coordinator-starts-no-worker-without-its-scripts.md), design section 5, The scripts check before a worker start);
  - at CI, the merge proof for the guard.
- **Writes.**
  - labels on the job ticket;
  - one status comment on each job ticket, edited in place;
  - start records on the job ticket, and for a work type in Anthropic's cloud the label `start:<kind>` after the start record (section 3.13);
  - claim and release comments on the lock issue, and a lock note (`lock not known job N claim <id>`) from a run that ends with a lock that is Not known and posts no release;
  - the pull request of a job, when no reviewer's session opened it. The GitHub Actions workflow never makes this write: its token has `pull-requests: read`, and the job waits for the session, then for the owner.
- **The lock.** With `-Lock comments`, for the cloud scheduled task, a run posts `claim job N token <random>`, waits 10 seconds, and reads the lock issue. After the last release, the claim with the lowest comment id wins. With `-Lock none`, for the GitHub Actions workflow, a concurrency group lets one run go at a time.
- **The host check.** `Get-SfCoordinatorHostProblem` reads the registry first. A run does nothing when the registry names the other host, or when the registry cannot be read.
- **Limits.** No step after 7 minutes, a claim is stale after 30 minutes, and 5 steps for one job in one run.
- **Failed reads.** A read that GitHub does not answer adds 1 to `failedReadRuns` in the status comment, and `failedReadSince` holds the time of the first one. When the reads fail for 2 hours, in 3 runs in a row or more, the status comment gets the read wait mark, `readWaitAt`. Then the job starts no worker and merges nothing, and the app shows it in Problems. When all reads work again, the coordinator takes the mark away and the job goes on. It never sets or removes `factory:needs-owner` for failed reads ([`ReadWait.ps1`](../src/SoftwareFactory/Private/steps/ReadWait.ps1), design section 14.1).
- **A stale head.** When the guard's head commit is not the head of the job read and the branch did not move, the run counts it in `staleHead` of the status comment. After 2 hours, in 3 runs in a row or more with the same two commits, the job waits for the owner. A run whose reads all work and that finds no such head takes the old count away ([`StaleHead.ps1`](../src/SoftwareFactory/Private/steps/StaleHead.ps1), design section 5).
- **Failed lock reads** ([SF-LOCK-UNKNOWN-1](backlog/sf-lock-unknown-1-a-lock-read-that-keeps-failing-reaches-the-owner.md), design section 5). A run that cannot read the lock issue writes nothing to the job. If it posts no release, it posts a lock note. A note comes from a run that could not read the lock issue, from a lock read that was Not known, or from a run that did steps and could not post its release. A run that holds the lock and counts 3 notes after the job's last release and after the owner's last answer makes the job wait for the owner, with the reason "Lock: Not known". The owner's answer is the time an owner last removed `factory:needs-owner` from the job ticket, read from its issue events. A run that held the lock at its last read that worked, with a claim younger than 15 minutes, posts its release after a failed read.
- **Tests.** [`Coordinator.Tests.ps1`](../tests/unit/Coordinator.Tests.ps1), with kill-resume tests. [`CoordinatorLock.Tests.ps1`](../tests/unit/CoordinatorLock.Tests.ps1). [`JobReader.Tests.ps1`](../tests/unit/JobReader.Tests.ps1). [`CoordinatorRoutine.Tests.ps1`](../tests/unit/CoordinatorRoutine.Tests.ps1) reads the prompt. [`ActionsHost.Tests.ps1`](../tests/unit/ActionsHost.Tests.ps1) reads the workflow template. [`CoordinatorNoMerge.Tests.ps1`](../tests/unit/CoordinatorNoMerge.Tests.ps1) parses the coordinator's code and fails on any path to the merge call.

### 3.4 The step table

The step table is one pure function ([design section 5, The step table](design.md#the-step-table)). It gets one read of a job and gives the one next step.
It makes no call to GitHub.

- **Code.** [`Private/steps/Get-SfNextStep.ps1`](../src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1). [`Get-SfJobLabelState.ps1`](../src/SoftwareFactory/Private/steps/Get-SfJobLabelState.ps1) reads the state, the round and the owner flag from the labels. [`JobStatusComment.ps1`](../src/SoftwareFactory/Private/steps/JobStatusComment.ps1) writes and reads the status comment.
- **Reads.** One read of the job, from the coordinator:
  - the labels, the workers and the verdicts;
  - the pull request, the `CI result` runs and main merged in;
  - the pause, the count of failed reads and the guard decision;
  - at Building and at Review, the changed files of the branch: whether one is on a risky path, and whether they are too many for a review ([`BranchRisk.ps1`](../src/SoftwareFactory/Private/steps/BranchRisk.ps1), design section 5, The branch risk step);
  - at each worker start, whether the scripts of its work type are on the default branch ([`WorkerScriptGate.ps1`](../src/SoftwareFactory/Private/steps/WorkerScriptGate.ps1)). With no answer, the step table asks the coordinator to read them (`ask-scripts`). A missing script starts no worker, and the job waits for the owner.
- **Writes.** Nothing. It returns actions, and the coordinator does them.
- **The status comment.** One comment on each job ticket holds a fenced JSON block (schema `job-status`) between two HTML comment markers, under plain lines for the owner.
- **Tests.** [`StepTable.Tests.ps1`](../tests/unit/StepTable.Tests.ps1), [`JobStatusComment.Tests.ps1`](../tests/unit/JobStatusComment.Tests.ps1), [`DoneMeans.Tests.ps1`](../tests/unit/DoneMeans.Tests.ps1), [`BranchRisk.Tests.ps1`](../tests/unit/BranchRisk.Tests.ps1) and [`WorkerScriptGate.Tests.ps1`](../tests/unit/WorkerScriptGate.Tests.ps1). The fixture `tests/fixtures/job-labels.json` holds the label rule for the step table and the app.

### 3.5 Routing

Routing chooses the work type of a job at Ready that has no `worker:<type>` label ([design section 7](design.md#7-work-types)).
It is tested code, never a model.

- **Code.** [`Private/registry/JobRouting.ps1`](../src/SoftwareFactory/Private/registry/JobRouting.ps1) and [`Select-SfWorkType.ps1`](../src/SoftwareFactory/Private/registry/Select-SfWorkType.ps1).
- **Reads.**
  - the job facts: the one `scope:` label, the one `complexity:` label and the `risk:` labels, in any case;
  - the `Paths` and `Needs` lines of the item file on the default branch;
  - the setting `complexity` of the settings file: where a builder of each complexity may run;
  - the registry, and the jobs that run for each builder.
- **Writes.** One `worker:<type>` label. The job stays at Ready. Routing writes no `risk:` label. The intake step writes `risk:risky` for a risky Paths entry. At Building and at Review, the branch risk step writes `risk:risky` when the branch changes a risky path that its item did not name ([design section 5](design.md#5-the-factory-coordinator), The branch risk step; `BranchRisk.ps1`).
- **Rules.** A feature goes to no builder: it waits for the owner. For one job, the first builder in the routing order that is on, can take the job and runs where the settings let its complexity run gets it. A fact that routing cannot read is Not known, and the job waits for the owner.
- **Tests.** [`Route.Tests.ps1`](../tests/unit/Route.Tests.ps1).

The coordinator writes the scope, complexity and risk labels at To sort, from the risk rules and the decider's answers (design section 4, The intake step; `JobFacts.ps1`; [`JobFacts.Tests.ps1`](../tests/unit/JobFacts.Tests.ps1)). The writer of the item file writes the `Paths` and `Needs` lines.
When no answer of the decider is there and the decider workflow is on, the coordinator asks the decider: one question record, then one start of the decider workflow (design section 6, How the coordinator asks the decider; `DeciderAsk.ps1`, `external/DeciderGitHub.ps1`; [`DeciderAsk.Tests.ps1`](../tests/unit/DeciderAsk.Tests.ps1); [SF-DECIDER-FIRE-1](backlog/sf-decider-fire-1-the-coordinator-asks-the-decider-at-to-sort.md)).

### 3.6 The work-type registry and the catalogue

The registry is `.factory/work-types.json` in the target (schema `work-types`).
It is the one place that says which tool fills each role.

- **Code.** [`Private/registry/WorkTypeRegistry.ps1`](../src/SoftwareFactory/Private/registry/WorkTypeRegistry.ps1) reads it, and [`RegistryRoles.ps1`](../src/SoftwareFactory/Private/registry/RegistryRoles.ps1) checks that each role has a choice.
- **The catalogue.** [`work-types.catalog.json`](../src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json) holds each work type. The install copies it. Only the starter set is on: the work types of the first end-to-end run ([design section 7, The starter set](design.md); [SF-WORKTYPE-STARTER-SET-1](backlog/sf-worktype-starter-set-1-a-built-in-starter-set-of-work-types.md)). A work type whose tool the owner does not have is off. The owner adds another work type with `-AcceptUnproven <key>`.
- **The Claude model.** Each work type of a Claude cloud scheduled task asks for "Newest Claude Opus". The task holds the word `opus`, and Anthropic decides the version. The owner can lock one exact id ([design section 7, The newest Claude model](design.md); [SF-MODEL-NEWEST-1](backlog/sf-model-newest-1-claude-workers-follow-the-newest-model.md)). [`Private/workers/SessionModel.ps1`](../src/SoftwareFactory/Private/workers/SessionModel.ps1) reads the model that a session really uses from its own log. The claim comment of a cloud worker holds it, in the line `Model:`. It decides nothing.
- **Proof values.** Each entry is `proven`, `to-prove` or `not-built`. No owner can accept a `not-built` entry, and routing never uses one.
- **Writes.** Nothing. The owner changes the registry with a pull request.
- **Tests.** [`Registry.Tests.ps1`](../tests/unit/Registry.Tests.ps1), [`RegistryRemovedType.Tests.ps1`](../tests/unit/RegistryRemovedType.Tests.ps1), [`WorkerScripts.Tests.ps1`](../tests/unit/WorkerScripts.Tests.ps1), [`ModelFamily.Tests.ps1`](../tests/unit/ModelFamily.Tests.ps1), [`SessionModel.Tests.ps1`](../tests/unit/SessionModel.Tests.ps1) and [`StarterSet.Tests.ps1`](../tests/unit/StarterSet.Tests.ps1).

| Role | Catalogue entries (proof value); the entry of the starter set in bold |
|---|---|
| Builder | **Claude cloud builder** (to prove); Claude Code on the PC (proven); GitHub Copilot CLI on the PC, GitHub Copilot cloud agent (each to prove) |
| Reviewer | **Claude cloud reviewer** (built, to prove: [SF-CLOUD-REVIEWERS-1](backlog/sf-cloud-reviewers-1-claude-reviewers-in-anthropics-cloud.md)); Claude reviewer on the PC, GitHub Copilot code review, GitHub Copilot CLI reviewer (each to prove) |
| Security reviewer | **Claude cloud security reviewer** (built, to prove); Claude security reviewer on the PC, GitHub Copilot CLI security reviewer (each to prove) |
| Coordinator | **GitHub Actions workflow** (to prove; the first end-to-end run uses it); Claude Code cloud scheduled task (to prove); Azure Functions app (not built) |
| Decider | **The decider workflow** ([`factory-decider.yml`](../src/SoftwareFactory/Templates/bootstrap/factory-decider.yml), to prove, for a public target), a GitHub Actions workflow of the target, writes the answer with the decider GitHub App's token; an answer from any other place counts for nothing ([design section 5](design.md#the-deciders-identity-sf-decider-source-1)). The model in it: Claude through the Claude Code GitHub Action, or GitHub Copilot CLI (each to prove). The coordinator reads the answer of a trusted decider source, and waits 30 minutes for it. The decider's prompt ([`decider.prompt.md`](../src/SoftwareFactory/Templates/decider.prompt.md)) and the code that writes its answer comment ([`DeciderRun.ps1`](../src/SoftwareFactory/Private/steps/DeciderRun.ps1); [`DeciderPrompt.Tests.ps1`](../tests/unit/DeciderPrompt.Tests.ps1)) are built: the model writes only the answer data, and the factory's code writes the comment ([SF-DECIDER-PROMPT-1](backlog/sf-decider-prompt-1-the-decider-writes-its-answer-comment.md)). The coordinator asks the decider only when the registry has the decider workflow on ([SF-DECIDER-FIRE-1](backlog/sf-decider-fire-1-the-coordinator-asks-the-decider-at-to-sort.md)). The workflow has two jobs, so the App's key is never on the runner that runs the model ([design section 5](design.md#the-deciders-identity-sf-decider-source-1); [`DeciderWorkflow.Tests.ps1`](../tests/unit/DeciderWorkflow.Tests.ps1)). No sandbox run measured it: [SF-DECIDER-SANDBOX-1](backlog/sf-decider-sandbox-1-a-sandbox-job-is-sorted-by-the-decider.md) |
| Layer-2 scan | Claude Security branch scan (proven) |
| Release security scan | **Claude Security** (proven); the target's code scanning (to prove) |

Each entry names a start, a status and a stop script ([SF-WORKTYPE-SCRIPTS-1](backlog/sf-worktype-scripts-1-the-scripts-each-entry-names.md)).
The contract of the scripts and the check that each script is on the default branch are built.
The coordinator runs the check before each worker start, so a work type with a missing script starts no worker ([SF-WORKTYPE-SCRIPTS-GATE-1](backlog/sf-worktype-scripts-gate-1-the-coordinator-starts-no-worker-without-its-scripts.md)).
The factory has script templates for the builders and the two Claude cloud reviewers in `Templates/bootstrap/work-types/`. The install writes the scripts of each work type that is on, gets a start record and has templates ([SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1](backlog/sf-worktype-scripts-bootstrap-1-the-bootstrap-writes-the-scripts.md)). The Claude reviewers on the PC have no templates. When the owner sets one on, Your actions names its scripts and says so.

### 3.7 The settings file

The settings file is `.factory/settings.json` in the target (schema `target-settings`).
It holds what is special to one target.

- **Code.** [`Public/Read-SfTargetSettings.ps1`](../src/SoftwareFactory/Public/Read-SfTargetSettings.ps1) and [`Private/settings/`](../src/SoftwareFactory/Private/settings/). [`Public/Test-SfRiskyPath.ps1`](../src/SoftwareFactory/Public/Test-SfRiskyPath.ps1) is the one classifier of risky paths.
- **Holds.**
  - the risky paths and the layer-2 scan paths;
  - the version limits, the version in work, the CI runners and the release steps;
  - the spend limits, and who makes the merge call;
  - the trusted sources and the owners. A trusted source has a kind: `coordinator`, `reviewer`, `securityReviewer`, `layer2ScanRecord`, `testRecord` or `decider` (version 7);
  - `testRecord`: with this section, the guard's test record check is on. It can list paths whose jobs need no test record. It gives the test command (`testCommand`) and the test patterns (`testPaths`) of the test record workflow (version 6);
  - `gamingCheck`: with `true`, the guard's gaming check is on;
  - `complexity`: the definition of a simple and of a complex job, and where a builder of each may run. Version 8 changed the default places of a complex job; an older file keeps the PC only;
  - the Factory control issue and the lock issue.
- **Reads, by the factory.** The coordinator and the merge proof read it from the default branch, never from a pull request branch.
- **Rules.** The reader reads each version from 2 to the newest. It refuses a file with an unknown schema version or with a required setting that is not there. It refuses a path pattern that holds `!`, `{`, `}` or a comma: write one path pattern for each path (design section 9 says how to write a real path that holds one). It names each reason.
- **Tests.** [`Settings.Tests.ps1`](../tests/unit/Settings.Tests.ps1).

### 3.8 The install, or bootstrap

The install puts the factory into a repository with one pull request ([design section 13](design.md#13-the-bootstrap-putting-the-factory-into-a-repository)).

```powershell
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|copilot|both> -PlanOnly
```

- **Code.** [`tools/Install-SfFactory.ps1`](../tools/Install-SfFactory.ps1) runs `Invoke-SfBootstrap`. [`Private/bootstrap/`](../src/SoftwareFactory/Private/bootstrap/) makes the plan, with no external call. [`Private/external/BootstrapGitHub.ps1`](../src/SoftwareFactory/Private/external/BootstrapGitHub.ps1) reads the target and writes. [`Private/external/FactorySource.ps1`](../src/SoftwareFactory/Private/external/FactorySource.ps1) reads the module files for the copy from the local factory clone, with `git`.
- **Reads.** The target's default branch, CI workflows, backlog, factory files, branch protection and the Factory control issue. The tools on the PC.
- **Writes.**
  - each factory label that the target does not have;
  - the Factory control issue, if there is none;
  - one pull request from `factory/bootstrap`, or from the next free name on the list to `factory/bootstrap-9` when the branch of an earlier run is still there and was merged with a merge commit (after a squash merge or a rebase merge, the owner deletes that branch first), with the settings file, the registry, the agent definitions and the `CI result` job;
  - in that pull request, for the GitHub Actions host, the coordinator workflow and the module copy;
  - in that pull request, the start, status and stop scripts of each work type that is on and gets a start record, from the templates that the catalogue names. It never changes a script that the target has;
  - in that pull request, when the Copilot cloud agent is on and the environment `factory-copilot-start` is ready, the workflow `factory-copilot-start.yml`, the three scripts of the work type and the module copy. Only then does it read that environment, with [`Private/external/FactoryReadyGitHub.ps1`](../src/SoftwareFactory/Private/external/FactoryReadyGitHub.ps1). The read never gets a secret's value.
- **Never.** It never pushes to the default branch, stores a secret, asks for the Copilot start token or starts a worker.
- **The readiness check.** `Test-SfFactoryReady` reads the target and writes nothing. It says Passed, Missing or Not known for each part.
- **Tests.** [`Bootstrap.Tests.ps1`](../tests/unit/Bootstrap.Tests.ps1), [`BootstrapRun.Tests.ps1`](../tests/unit/BootstrapRun.Tests.ps1), [`ActionsBootstrap.Tests.ps1`](../tests/unit/ActionsBootstrap.Tests.ps1), [`CopilotStartBootstrap.Tests.ps1`](../tests/unit/CopilotStartBootstrap.Tests.ps1), [`WorkTypeScriptBootstrap.Tests.ps1`](../tests/unit/WorkTypeScriptBootstrap.Tests.ps1), [`InstallNovice.Tests.ps1`](../tests/unit/InstallNovice.Tests.ps1), [`FactoryReady.Tests.ps1`](../tests/unit/FactoryReady.Tests.ps1).

### 3.9 The merge command

The merge command is the one way that the factory makes a merge call today ([design section 5, The merge command](design.md#5-the-factory-coordinator)).

```powershell
./tools/Merge-SfJob.ps1 -Repository <owner>/<repo> -Job <issue> -PullRequest <number>
```

- **Code.** [`tools/Merge-SfJob.ps1`](../tools/Merge-SfJob.ps1) runs `Invoke-SfJobMerge`. [`Private/mergecommand/MergeCommandPlan.ps1`](../src/SoftwareFactory/Private/mergecommand/MergeCommandPlan.ps1) makes the plan. [`Private/external/MergeCommandGitHub.ps1`](../src/SoftwareFactory/Private/external/MergeCommandGitHub.ps1) holds the merge call, the factory's one PUT.
- **Reads.** The merge proof, with the same reads as the guard's proof.
- **Writes, in this order.** The merge call, with the commit that the guard allowed. Then the removal of the start labels and of `ready-to-merge`, then the label `factory:merged`, then the removal of `factory:ci`, then the status comment.
- **One writer.** The labels and the status comment go through the coordinator's writers in `CoordinatorGitHub.ps1`. The merge command has no writer of its own for them.
- **Rules.** If a commit came after the check, GitHub refuses the merge. A merge call with no answer is Not known, and a second run reads before it acts.
- **Tests.** [`MergeCommand.Tests.ps1`](../tests/unit/MergeCommand.Tests.ps1).

### 3.10 The control panel and its demo mode

The control panel is one HTML page, [`src/app/index.html`](../src/app/index.html), with plain JavaScript and no build step ([design section 11](design.md#11-the-software-factory-app)).
It only shows and asks. Nothing that moves a job runs in it.

```powershell
Start-SfApp -Repository <owner>/<repo>
```

- **The data interface.** [`src/app/external/data.js`](../src/app/external/data.js) has four sources. The server source reads a fresh snapshot from `Start-SfApp`. The snapshot source reads a file from `tools/Export-SfAppSnapshot.ps1`. The live source answers Not known. The demo source reads example data.
- **The local server.** `Start-SfApp` listens on 127.0.0.1 only and serves a fixed list of files. [`Private/app/`](../src/SoftwareFactory/Private/app/) holds its rules. [`Private/external/AppServerListener.ps1`](../src/SoftwareFactory/Private/external/AppServerListener.ps1) and [`AppSnapshotGitHub.ps1`](../src/SoftwareFactory/Private/external/AppSnapshotGitHub.ps1) hold the listener and the reads.
- **Reads.** Every issue, the comments of each job ticket (never the control issue or the lock issue), every pull request, the `CI result` runs, and the two factory files (schema `app-snapshot`). The snapshot names the pull request of each job by the coordinator's own rule.
- **What happened to a job.** [`Private/app/AppJobEvents.ps1`](../src/SoftwareFactory/Private/app/AppJobEvents.ps1) turns the records on a job ticket into `events` of the snapshot, with the factory's own readers. An event also holds the session page and the model that a cloud worker used. A comment of an account that the settings file does not name is no event.
- **The page reads again by itself.** With the source `Start-SfApp`, the page waits between two reads by the count of GitHub requests of the last read. `Start-SfApp` stops a read when an owner action waits.
- **Writes.** Only two owner actions, pause and resume: one label on the Factory control issue (schemas `app-action` and `app-action-answer`). The server checks first that `gh` runs as an account in `owners`.
- **The demo mode.** `Start-SfApp -Demo`, or `src/app/demo.html` as a local file, shows the same page with the example data in `src/app/demo/`. It reads nothing from GitHub and writes nothing.
- **Tests.** [`AppServer.Tests.ps1`](../tests/unit/AppServer.Tests.ps1), [`AppSnapshot.Tests.ps1`](../tests/unit/AppSnapshot.Tests.ps1), [`AppJobEvents.Tests.ps1`](../tests/unit/AppJobEvents.Tests.ps1), [`AppDemo.Tests.ps1`](../tests/unit/AppDemo.Tests.ps1). The node tests in [`tests/js/`](../tests/js/) lift the page's own functions with `_harness.js`.

### 3.11 The schemas: contract-first

Every document that crosses a part boundary has a JSON schema (draft 2020-12) in [`schemas/`](../schemas/), with a valid sample in `schemas/samples/`.
No live PowerShell object crosses a boundary.

| Schema | Written by | Read by |
|---|---|---|
| `target-settings` | the install; the owner | the coordinator, the merge proof, the app |
| `work-types` | the install; the owner | the coordinator, routing, the app |
| `job-status` | the coordinator; the merge command | the coordinator, the app |
| `merge-proof` | `New-SfMergeProof` | the guard |
| `guard-decision` | the guard | the step table, the merge command |
| `app-snapshot` | `Start-SfApp`, `tools/Export-SfAppSnapshot.ps1` | the page |
| `app-session` | `Start-SfApp` | the page |
| `app-action` | the page | `Start-SfApp` |
| `app-action-answer` | `Start-SfApp` | the page |
| `test-run-result` | `Invoke-SfTestRecordRun` | `Publish-SfTestRecord` |
| `worker-script-input` | `New-SfWorkerScriptInput` | a start, status or stop script |
| `worker-script-result` | a start, status or stop script | `ConvertFrom-SfWorkerScriptResult` |
| `job-facts-answer` | the decider's model, then `New-SfDeciderAnswerComment` | the coordinator (`Get-SfJobFactsAnswer`, `ConvertFrom-SfJobFactsAnswer`) |
| `decider-input` | `New-SfDeciderInput` | the decider's model |

Each schema file gives its own version in `schemaVersion`. A schema change bumps it, with an entry in [`schema-changes.md`](schema-changes.md) and a test.
[`Schemas.Tests.ps1`](../tests/unit/Schemas.Tests.ps1) checks each schema against its samples.

### 3.12 CI and the gates

[`.github/workflows/ci.yml`](../.github/workflows/ci.yml) runs on each pull request and each push to `main`, on GitHub-hosted Ubuntu and Windows runners.

- The job `tests` is a matrix of 7 jobs. Each job runs `./tools/Invoke-SfTests.ps1 -NoJs` with one share of the Pester files. Share 1 also runs PSScriptAnalyzer, beside the tests. The time limit of each job is 30 minutes.
- The job `windows` is a matrix of 7 jobs on `windows-latest`. Each job runs `./tools/Invoke-SfTests.ps1` with one share of the Pester files. Share 1 also runs PSScriptAnalyzer beside the tests, and then the node tests. The time limit is the same.
- Each job makes the split again, from the files of the commit and the seconds in `tests/test-timings.json`. A share that passed reports its split id and its count of files.
- [`tools/Invoke-SfPesterParallel.ps1`](../tools/Invoke-SfPesterParallel.ps1) cuts a very heavy test file into parts by its top-level Describe blocks. A file is cut when it takes 60 s or more, and more than one twenty-eighth of the time of all the files. A part counts as one file in the split and in the report.
- A job runs its share as groups at once, each in its own process: one group for each processor up to 4, and on a larger machine half of the processors, at most 6. A full run on a PC or in a cloud session has the same rule (`Get-SfDefaultTestGroups`).
- Each part proves that it ran all the tests of its blocks, and no other test. A file that the parser cannot divide safely runs whole.
- The runner stops before any test when the split lost a test file, and names it. Two files whose names differ only in case give this error on Linux.
- In GitHub Actions, each share writes the seconds of its files and blocks to the log. [`tools/Update-SfTestTimings.ps1`](../tools/Update-SfTestTimings.ps1) reads the logs and writes `tests/test-timings.json`. For the plan of CI, give it 3 runs or more: `-RunPath`, with one folder for each run and the log of each job in it. It leaves out a job that took 3 times as long as in the other runs or more, and names it. Then it writes the median of the runs for each system, and of the two systems the larger one. A run gives a warning when those times are too old for an even split. A warning never fails the run.
- The job `js` runs the node tests on Ubuntu.
- The job `CI result` needs the three, with `if: always()`. It passes only when every other job gave success. On each system, every share must report the same split, and the files of the shares, with their parts, must add up to every test file. The two systems must count the same test files.
- Each action is pinned by its full commit SHA. The workflow token has `contents: read` only.

[`tools/Invoke-SfTests.ps1`](../tools/Invoke-SfTests.ps1) pins Pester 5.9.1 and PSScriptAnalyzer 1.25.0, and runs these gates:

| Gate | What it refuses |
|---|---|
| PSScriptAnalyzer | an analyzer error or a syntax error in `src/` or `tools/`, a file that the analyzer did not read, or an analyzer that did not finish |
| [`SourceHygiene`](../tests/unit/SourceHygiene.Tests.ps1) | a control character in a file |
| [`NoLiveIdentifiers`](../tests/unit/NoLiveIdentifiers.Tests.ps1) | a real email, an id that looks real, a GitHub URL that names a real account |
| [`Boundary`](../tests/unit/Boundary.Tests.ps1) | an external call outside the boundary folders |
| [`Ledger`](../tests/unit/Ledger.Tests.ps1) | a malformed item file or board line |
| [`CopilotInstructions`](../tests/unit/CopilotInstructions.Tests.ps1) | a generated Copilot file that does not match its sources |
| [`CoordinatorNoMerge`](../tests/unit/CoordinatorNoMerge.Tests.ps1) | a code path of the coordinator that can reach the merge call |
| [`CiResult`](../tests/unit/CiResult.Tests.ps1) | a `CI result` job that passes on any result but success, or on shares that do not agree, or a time limit of the `tests` or the `windows` job that is not 30 minutes |
| [`ProductNames`](../tests/unit/ProductNames.Tests.ps1) | an old product name in the documents |
| [`FactoryWords`](../tests/unit/FactoryWords.Tests.ps1) | a word of a target's product in any file |
| [`ModuleWords`](../tests/unit/ModuleWords.Tests.ps1) | a passive, an -ing word or a sentence that is too long in the module's text |
| [`ReadmeQuickStart`](../tests/unit/ReadmeQuickStart.Tests.ps1) | a command, a link or a picture in README.md, the user guide or this document that is not real; in the agent guide, `docs/agent-guide.md`, a command that is not real or that the prompts do not allow |
| [`DocumentState`](../tests/unit/DocumentState.Tests.ps1) | a link in README.md, the user guide, the agent guide or a list of open work in this document that calls a closed item not finished; an exported cmdlet, a schema or a permission of the coordinator workflow that this document does not name |
| [`AgentGuide`](../tests/unit/AgentGuide.Tests.ps1) | in the agent guide, a missing or changed rule that a prompt depends on; a list of risky paths that does not name the guide, the prompts and the rule files of this repository |

### 3.13 The cloud worker start

A work type in Anthropic's cloud starts by its own cloud scheduled task ([design section 7, How a worker starts](design.md#how-a-worker-starts-sf-worktype-scripts-1)).
It is built, and it ran once in `factory-sandbox`: one coordinator run and one cloud worker run took job ticket 46 to a pushed branch.
It is not proven end to end ([SF-FLOWS-1](backlog/sf-flows-1-end-to-end-flows.md)).

- **How a run starts.** The coordinator writes the start record, then the label `start:<kind>`. The label event starts the task. The fixed prompt of the builder is [`src/routines/cloud-worker.prompt.md`](../src/routines/cloud-worker.prompt.md). The reviewer has [`src/routines/cloud-reviewer.prompt.md`](../src/routines/cloud-reviewer.prompt.md), and the security reviewer has [`src/routines/cloud-security-reviewer.prompt.md`](../src/routines/cloud-security-reviewer.prompt.md).
- **Code.** [`Public/Invoke-SfCloudWorkerStart.ps1`](../src/SoftwareFactory/Public/Invoke-SfCloudWorkerStart.ps1) is the entry point. [`Private/workers/CloudWorkerStart.ps1`](../src/SoftwareFactory/Private/workers/CloudWorkerStart.ps1) holds the start label, the claim and the start decision. [`Public/Get-SfWorkerJobText.ps1`](../src/SoftwareFactory/Public/Get-SfWorkerJobText.ps1) is the second command of the prompt: it prints the start record and the trusted records only. Its rules are in [`Private/workers/WorkerJobText.ps1`](../src/SoftwareFactory/Private/workers/WorkerJobText.ps1). [`Public/Open-SfJobPullRequest.ps1`](../src/SoftwareFactory/Public/Open-SfJobPullRequest.ps1) is the last command of a reviewer: it opens the job's pull request, when the step table says that it is due. [`Public/Publish-SfReviewRecord.ps1`](../src/SoftwareFactory/Public/Publish-SfReviewRecord.ps1) is the command before it: it posts the record on the start commit. [`Private/workers/WorkerScript.ps1`](../src/SoftwareFactory/Private/workers/WorkerScript.ps1) holds the script contract. [`Private/external/WorkerScriptRun.ps1`](../src/SoftwareFactory/Private/external/WorkerScriptRun.ps1) runs the start script.
- **Reads.** The settings file and the registry from the default branch, the job ticket and its comments, the pause, and the start script from the default branch.
- **Writes.** Up to 3 claim comments on the job ticket, one for each try. In Anthropic's cloud, a claim comment also names the page of its session on claude.ai. With a start script answer of `refused` or `failed`, the end record with `failed`. From `Open-SfJobPullRequest`, one pull request, when the branch has none and the review is complete, and one note on the job ticket. From `Publish-SfReviewRecord`, one record comment, when the start commit has none. A reviewer runs no code of the branch, and its folder holds the rules commit of the default branch.
- **Rules.** A start record counts only from a coordinator source of the settings file. Only the run with the lowest claim starts the worker. A read that fails is Not known, and the command starts nothing.
- **Not proven yet.** The test tools of the prompt in a live cloud run ([SF-CLOUD-TEST-TOOLS-1](backlog/sf-cloud-test-tools-1-a-cloud-worker-gets-pester-and-psscriptanalyzer-from-pinned-files.md)), and a stop of a cloud worker ([SF-CLOUD-WORKER-STOP-1](backlog/sf-cloud-worker-stop-1-a-stopped-job-does-not-stop-a-worker-in-anthropics-cloud.md)).
- **Tests.** [`CloudWorkerStart.Tests.ps1`](../tests/unit/CloudWorkerStart.Tests.ps1) and [`CloudWorkerRoutine.Tests.ps1`](../tests/unit/CloudWorkerRoutine.Tests.ps1), which reads the prompt. [`WorkerJobText.Tests.ps1`](../tests/unit/WorkerJobText.Tests.ps1), which also reads each worker prompt and agent definition.

## 4. Where state lives, and the external call boundary

**All state lives on GitHub.**
The PC, the session and the control panel hold no state of a job (design rule 4).

| State | Where it is on GitHub |
|---|---|
| The state of a job | One `factory:` label on the job ticket |
| The round, the work type, the risk, the scope and the complexity | `round:<n>`, `worker:<type>`, `risk:`, `scope:` and `complexity:` labels |
| Waits for the owner | The label `factory:needs-owner`, beside the state label |
| The reason, the checks, the count and the time of failed reads, and the read wait mark | The status comment of the job ticket |
| A worker that runs, and its result | A start record and an end record, comments on the job ticket |
| The start of a cloud worker | The label `start:<kind>`, which only makes an event and comes off after the claim, and claim comments on the job ticket |
| A review verdict | A record comment with `Verdict:` and the commit it reviewed |
| The pause | The label `factory:paused` on the Factory control issue, set by an owner |
| The lock of the cloud scheduled task | Claim and release comments on the lock issue |
| The settings and the registry | `.factory/settings.json` and `.factory/work-types.json` on the default branch |
| The spec of the job | The item file in `docs/backlog/` of the target |

A coordinator run reads all of it again each time.
So a run that stops at any point leaves a state that the next run can read, and every step is safe to run again.

**The external call boundary.** Every call that leaves the process is in [`src/SoftwareFactory/Private/external/`](../src/SoftwareFactory/Private/external/), or in `src/app/external/` for the page.
That is a hard rule (CLAUDE.md hard rule 2), and the `Boundary` gate fails on a call anywhere else.

- `GitHubRest.ps1` holds `Invoke-SfGitHubRest`, the one general call to the GitHub REST interface through `gh api`.
- Every call that is not a GET must be on one list, `Get-SfGitHubWriteShape`, with its method and the exact shape of its path. The boundary refuses any other call before `gh` runs ([design section 14.1](design.md#141-the-boundary-retries-safe-calls-and-a-failed-read-is-a-wait)).
- It retries a safe call up to 3 times: a GET, a label add, a label remove and a comment edit ([design section 14.1](design.md#141-the-boundary-retries-safe-calls-and-a-failed-read-is-a-wait)).
- It never retries a new comment, a new pull request or the merge call. An error after such a call is Not known.
- Each part has its own boundary file in that folder, for example `CoordinatorGitHub.ps1` and `MergeProofGitHub.ps1`. `WorkerScriptRun.ps1` runs a worker script in a new `pwsh` process, with a time limit.

**Why this makes the tests possible.** Every other function is pure logic.
A test replaces the boundary functions with Pester mocks, and drives the logic with GitHub answers of a real shape.
Each test file that loads the module calls `Block-SfExternalCalls` ([`tests/unit/_ExternalGuard.ps1`](../tests/unit/_ExternalGuard.ps1)), so an escaped `gh`, `git` network call or `az` call fails the test.
No test calls GitHub, Azure or Claude.

## 5. The security model

**One identity for each role** ([design section 5](design.md#one-identity-for-each-role-sf-verdict-source-1)).
Today most roles use the owner's GitHub login.

| Role | Identity today |
|---|---|
| Builder | The owner's login. A GitHub Copilot cloud agent posts as its own account (login not verified). |
| Reviewer and security reviewer | The trusted source that the install writes: the owner's login through the Claude GitHub App. That is how a Claude Code cloud scheduled task posts. |
| Coordinator, cloud scheduled task | The owner's login through the Claude GitHub App |
| Coordinator, GitHub Actions workflow | `github-actions[bot]`, with the workflow's `GITHUB_TOKEN` |
| Decider | The owner's decider GitHub App, used only by the job `post` of the decider workflow. The owner makes it ([SF-DECIDER-SOURCE-1](backlog/sf-decider-source-1-the-decider-posts-as-an-identity-of-its-own.md)). A decider answer from a login that another role uses counts for nothing. |
| Merger | The owner, with the merge command |

The Claude reviewer and the Claude security reviewer run in Anthropic's cloud (decided 2026-12-30). They are built, and no sandbox run measured the identity of their records ([SF-CLOUD-REVIEWERS-1](backlog/sf-cloud-reviewers-1-claude-reviewers-in-anthropics-cloud.md)). A reviewer that the owner sets on the PC posts with `gh`. That comment carries no GitHub App, so it does not match that trusted source. The install's report and the readiness line Reviewer source say so.

A builder can write a comment with the login of a reviewer.
While the owner runs the merge command, the owner is the check.
When `factoryMergesByItself` is true, the guard refuses a verdict from a login that a builder, the coordinator or the decider can also use.
The install writes `factoryMergesByItself` false.

**The guard decides every merge by rules.**

- The merge call carries the commit that the guard checked. GitHub refuses it after a later push.
- A comment counts as a record only from a trusted source in the settings file on main: its login and its GitHub App.
- A record that was edited after it was made is Not known.
- The pause counts only from an owner's own label write, with no GitHub App.
- A check that could not run is Not known. The guard refuses it, and the job waits for the owner.

**The coordinator workflow** has `issues: write`, `pull-requests: read`, `contents: read` and `actions: write`, and nothing else.
It opens no pull request, so it only reads them.
The `actions: write` permission lets it ask the merge workflow to run ([design section 14.5](design.md#145-the-coordinator-host-is-a-choice-in-the-registry)).
No pull request event starts it. It checks out only `.factory/module/` from the default branch, never the code of a pull request.
Event text reaches the script only through environment variables.

**The control panel is local only.**

- `Start-SfApp` listens on 127.0.0.1, on a free port.
- A one-time launch token gives the page a session token. Every other `/api/` request needs that session token.
- The server refuses a wrong `Host` header and a wrong `Origin` header, and sends no CORS header.
- The page never gets a GitHub token. `gh` holds the owner's sign-in.
- The server stops after 60 minutes, or after `-Minutes`, at most 480.

**No secret in the repository.**
The factory stores no token and no key.
The PC uses the `gh` sign-in of the owner, and the GitHub Actions workflow uses its own `GITHUB_TOKEN`.
The `NoLiveIdentifiers` gate refuses emails, ids and GitHub URLs of real accounts.

**What is not in place yet:**

- A reviewer GitHub App, so that a builder cannot write as the reviewer: [SF-REVIEWER-APP-1](backlog/sf-reviewer-app-1-the-reviewer-posts-as-its-own-github-app.md), [SF-SECURITY-REVIEWER-APP-1](backlog/sf-security-reviewer-app-1-the-reviewer-can-write-a-security-pass.md).
- A check of the tables of a record that a session posts in another way than with the command: [SF-REVIEW-READS-RECORD-1](backlog/sf-review-reads-record-1-a-record-posted-in-another-way-has-no-check-of-its-tables.md).
- A coordinator identity that no other process of the owner can use: [SF-COORDINATOR-IDENTITY-1](backlog/sf-coordinator-identity-1-the-coordinator-is-the-factory-github-app.md), [SF-COORDINATOR-SOURCE-1](backlog/sf-coordinator-source-1-other-routines-match-the-coordinator.md).
- On the GitHub Actions host, any workflow can write as `github-actions[bot]`: [SF-ACTIONS-HOST-IDENTITY-1](backlog/sf-actions-host-identity-1-any-workflow-can-write-as-the-coordinator.md).
- On the GitHub Actions host, a job waits for the owner when the session of the last reviewer ended before it opened the pull request: [SF-PR-OPEN-RECOVERY-1](backlog/sf-pr-open-recovery-1-the-owner-opens-a-pull-request-that-no-session-opened.md).
- The factory's own GitHub App, which an unattended merge needs: [SF-ACTIONS-HOST-MERGE-1](backlog/sf-actions-host-merge-1-the-actions-host-makes-the-merge-call.md).
- The merge command does not take the coordinator's lock: [SF-MERGE-COMMAND-LOCK-1](backlog/sf-merge-command-lock-1-the-merge-command-takes-the-coordinator-lock.md).
- The fixes from the whole-system review of security and practice. The [review report](reviews/2026-11-30-security-and-engineering-review.md) lists each finding and the item that holds it.

## 6. The technology, and its trade-offs

The factory is two things: a PowerShell 7 module, and one HTML page with plain JavaScript.

**Why a PowerShell 7 module.**

- Most of the work is calls to `gh` and `git`, and rules on their JSON answers. A shell language does this well.
- PowerShell 7 runs on Windows, macOS and Linux.
- The GitHub-hosted Ubuntu runner has PowerShell 7 and `gh`, so the GitHub Actions host needs no install step ([design section 14.5](design.md#145-the-coordinator-host-is-a-choice-in-the-registry)).
- Pester mocks a boundary function, so every rule has a unit test with no network.

**Why a plain JavaScript page.**

- The page has no build step and no package. `Start-SfApp` serves it, and a browser can open the demo as a local file.
- The node tests lift the page's own functions and run them.

**The trade-offs of this delivery.**

- The owner must install PowerShell 7 and `gh` first.
- The owner starts each command from a command line. There is no desktop app and no icon.
- The module is not on the PowerShell Gallery yet. The owner runs it from a clone ([SF-GALLERY-PUBLISH-1](backlog/sf-gallery-publish-1-the-module-on-the-powershell-gallery.md)).
- [`tools/Build-SfModulePackage.ps1`](../tools/Build-SfModulePackage.ps1) makes the folder of the module package, with the schemas, the page and the agent guide in it ([`ModulePackage.Tests.ps1`](../tests/unit/ModulePackage.Tests.ps1)). An installed module cannot write the module copy of a target, so a first install needs a clone ([SF-PACKAGE-MODULE-COPY-1](backlog/sf-package-module-copy-1-an-installed-module-writes-the-module-copy.md)).
- There is no signed installer. Nobody has measured the install on a clean PC for a security warning ([SF-INSTALL-CLEAN-PC-1](backlog/sf-install-clean-pc-1-the-install-on-a-clean-pc.md)).
- `Start-SfApp` is measured on Windows only ([SF-APP-LOCAL-2](backlog/sf-app-local-2-start-sfapp-on-every-system.md)).

The independent security and engineering review looked at this delivery choice ([the review report](reviews/2026-11-30-security-and-engineering-review.md), section 4).
It recommends that the module stays the engine, and that a small signed Windows desktop app goes around it later. The owner decides ([SF-DELIVERY-ROUTE-1](backlog/sf-delivery-route-1-how-the-owner-installs-the-app.md)).
[Design section 14.6](design.md#146-one-install-the-powershell-gallery-module-and-the-app-on-127001) holds the reasons for the choice today.

## 7. What is not built yet

- The decider, which sorts each new item: [SF-DECIDER-1](backlog/sf-decider-1-the-decider.md).
- The end record of the GitHub Copilot cloud agent: [SF-WORKER-START-GITHUB-1](backlog/sf-worker-start-github-1-the-scripts-of-the-copilot-cloud-agent.md).
- The scripts of the Claude reviewers on the PC: [SF-REVIEWER-RULES-CHECKOUT-1](backlog/sf-reviewer-rules-checkout-1-the-reviewer-start-script-checks-out-the-rules-commit.md). The two Claude cloud reviewers are built, and no sandbox run measured them: [SF-CLOUD-REVIEWERS-1](backlog/sf-cloud-reviewers-1-claude-reviewers-in-anthropics-cloud.md).
- The coordinator's merge call: [SF-COORDINATOR-MERGE-1](backlog/sf-coordinator-merge-1-the-coordinator-makes-the-merge-call.md), [SF-ACTIONS-HOST-MERGE-1](backlog/sf-actions-host-merge-1-the-actions-host-makes-the-merge-call.md).
- A wake label at the end of each worker: [SF-WAKE-LABEL-1](backlog/sf-wake-label-1-every-worker-ends-with-a-wake-label.md).
- A record of the coordinator's own runs: [SF-COORDINATOR-HEARTBEAT-1](backlog/sf-coordinator-heartbeat-1-the-coordinator-writes-a-record-of-its-runs.md).
- Owner actions in the control panel other than the pause: [SF-APP-ACTIONS-1](backlog/sf-app-actions-1-the-owner-acts-from-the-app.md).
- The live cloud run of the test tools of a cloud worker: [SF-CLOUD-TEST-TOOLS-1](backlog/sf-cloud-test-tools-1-a-cloud-worker-gets-pester-and-psscriptanalyzer-from-pinned-files.md).
- Builders in the cloud, and the GitHub Copilot builders: [SF-CLOUD-BUILDER-1](backlog/sf-cloud-builder-1-claude-cloud-builder.md), [SF-COPILOT-AGENT-1](backlog/sf-copilot-agent-1-copilot-coding-agent.md), [SF-COPILOT-CLI-1](backlog/sf-copilot-cli-1-copilot-cli-builder.md).
- Features, priority, versions and releases: [SF-FEATURES-1](backlog/sf-features-1-features-split-into-parts.md), [SF-PRIORITY-1](backlog/sf-priority-1-the-owners-priority.md), [SF-VERSIONS-1](backlog/sf-versions-1-the-version-rule.md), [SF-RELEASE-FLOW-1](backlog/sf-release-flow-1-release-across-two-repositories.md).
- Releases of the factory itself: [SF-FACTORY-RELEASES-1](backlog/sf-factory-releases-1-the-factory-has-releases.md).
- The Azure Functions coordinator, parked: [SF-FUNCTION-FALLBACK-1](backlog/sf-function-fallback-1-azure-functions-coordinator.md).
- One job from intake to merged with every gate, in the sandbox: [SF-FLOWS-1](backlog/sf-flows-1-end-to-end-flows.md).
- The outer loop, which reads feedback after a merge and sorts it: [SF-OUTER-LOOP-1](backlog/sf-outer-loop-1-the-factory-reads-feedback-after-a-merge.md).
- The memory loop, which makes rules and checks from memory notes: [SF-MEMORY-LOOP-1](backlog/sf-memory-loop-1-fix-verdicts-become-rules-and-checks.md).
- What "done" means for a job: the owner's choice when the decider is not sure: [SF-DONE-MEANS-OWNER-1](backlog/sf-done-means-owner-1-the-owner-chooses-the-sentences-when-the-decider-is-not-sure.md).
- The test record workflow in the install, its GitHub App, and its run in the sandbox, so that the guard's test record check can be on: [SF-TEST-RECORD-WORKFLOW-1](backlog/sf-test-record-workflow-1-the-bootstrap-writes-the-test-record-workflow.md), [SF-TEST-RECORD-APP-1](backlog/sf-test-record-app-1-the-test-record-github-app-and-its-environment.md), [SF-TEST-RECORD-SANDBOX-1](backlog/sf-test-record-sandbox-1-the-test-record-workflow-runs-in-the-sandbox.md).
- The checks that the seam with no person needs: [SF-WEAK-TEST-CHECK-1](backlog/sf-weak-test-check-1-a-pull-request-that-weakens-a-test-is-refused-or-reviewed.md), [SF-CHECK-SAYS-WHERE-1](backlog/sf-check-says-where-1-a-refusal-names-the-proof-and-the-place.md).
- The gaming question for a reviewer of another model family, and the sandbox run of the gaming check: [SF-GAMING-ROUTE-1](backlog/sf-gaming-route-1-the-gaming-question-goes-to-a-reviewer-of-another-model-family.md), [SF-GAMING-SANDBOX-1](backlog/sf-gaming-sandbox-1-a-fix-that-games-its-test-is-refused-in-the-sandbox.md).
- Judgement questions with choices and a recommendation, and one job for one cause: [SF-JUDGEMENT-QUESTIONS-1](backlog/sf-judgement-questions-1-a-question-to-the-owner-has-choices-and-a-recommendation.md), [SF-ONE-WORKER-PER-KIND-1](backlog/sf-one-worker-per-kind-1-one-cause-gets-one-job.md).

The full list of open work is the board: run `./tools/Update-SfBoard.ps1`.
