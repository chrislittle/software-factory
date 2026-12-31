# Software Factory user guide

This guide is for the owner of a target repository.
You do not need to be a programmer to use it.
It tells you how to read the control panel and how to do your daily tasks.

The [README](../README.md) tells you how to install the factory.
Before the install, read [which plans you need](plans.md).
You can ask an AI agent to do the install: section 12 has the prompts that you copy.
Section 11 tells you what you decide, and what the factory decides.
The [design](design.md) tells you how each part works inside.

Every picture in this guide comes from the demo of the control panel.
The demo shows example data. It reads nothing from GitHub, and it writes nothing to GitHub.

## Contents

1. [What the control panel is](#1-what-the-control-panel-is)
2. [Open the control panel](#2-open-the-control-panel)
3. [The parts of the page](#3-the-parts-of-the-page)
4. [The top bar](#4-the-top-bar)
5. [The screens](#5-the-screens)
   - [Live view](#live-view)
   - [Backlog](#backlog)
   - [Versions](#versions)
   - [Releases](#releases)
   - [Repository](#repository)
   - [History](#history)
   - [Trends](#trends)
   - [Work types](#work-types)
   - [Routing rules](#routing-rules)
   - [Version rules](#version-rules)
   - [Compute](#compute)
   - [Connections](#connections)
   - [Settings](#settings)
6. [The job panel](#6-the-job-panel)
7. [Daily tasks](#7-daily-tasks)
   - [Write a backlog item](#write-a-backlog-item)
   - [Open a job ticket](#open-a-job-ticket)
   - [Watch the jobs](#watch-the-jobs)
   - [Do Your actions](#do-your-actions)
   - [Merge a job](#merge-a-job)
   - [Pause the factory and remove the pause](#pause-the-factory-and-remove-the-pause)
8. [When the page says Not known](#8-when-the-page-says-not-known)
9. [How to stop](#9-how-to-stop)
10. [Words in this guide](#10-words-in-this-guide)
11. [The three loops and your three decisions](#11-the-three-loops-and-your-three-decisions)
12. [Ask an AI agent to install, update or check the factory](#12-ask-an-ai-agent-to-install-update-or-check-the-factory)

---

## 1. What the control panel is

The control panel is a web page on your PC.
It shows the jobs of one target repository, and the state of each job.

- The control panel only shows the factory. The coordinator moves each job, not the page.
- The state of each job is on GitHub, in labels, issues and comments. The page reads it from there.
- Today the page can do one thing on GitHub: it can pause the factory, and remove the pause.
- For every other action, you act on GitHub. [Coming](backlog/sf-app-actions-1-the-owner-acts-from-the-app.md): more owner actions in the page.

If the page has no data for a part, it says "Not known" or "Not known yet", and why.
The page never shows a guess.

---

## 2. Open the control panel

Run each command in `pwsh`, in your clone of the factory.
Load the module first:

```powershell
Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1
```

### For your target

```powershell
Start-SfApp -Repository <owner>/<repo>
```

- The command needs `gh`, signed in to your GitHub account.
- It serves the page at `http://127.0.0.1:<port>/` on this PC only. Nothing goes on a public web page.
- It opens your default browser at that page.
- It runs in your PowerShell window. It stops after 60 minutes, or after `-Minutes <n>`.
- To choose the port, add `-Port <n>`. With no port, the system gives a free port.
- To open no browser, add `-NoBrowser`. The command then writes the address in the window. Open that address yourself.

### The demo

The demo shows the same page with example data. Use it to learn the page before you have a target.

```powershell
Start-SfApp -Demo
```

- The demo needs no `gh`, no repository and no sign-in.
- If you have only a browser, open the file `src/app/demo.html` in it.
- Every demo screen shows the notice "Demo: example data. Nothing here reads or writes GitHub."
- The pause in the demo changes only the page. A reload starts the demo again, with the pause off.

### Stop the control panel

- Press Ctrl+C in the PowerShell window. The page stops, and the port closes.
- If you do nothing, the page stops after the time of `-Minutes`.

---

## 3. The parts of the page

![The Live view of the demo. The top bar is at the top. The left menu is on the left. The stages of the jobs fill the rest of the page.](images/guide/live-view.png)

The page has three parts:

1. **The top bar.** It shows the state of the whole factory. Section 4 tells you each part.
2. **The left menu.** It opens each screen. The Operate group shows the work. The Set up group shows how the factory is set.
3. **The screen.** It shows the screen that you chose in the left menu.

- A number beside Live view in the left menu is the count of open jobs.
- A red number beside Connections is the count of reads that are Not known.
- Every panel and dialog has a Close or Cancel button. The Escape key does the same as that button.

---

## 4. The top bar

![The top bar of the demo. From the left: the repository, the version, the pause, the coordinator, Problems, Your actions, the CI result of main, Connections and the source.](images/guide/top-bar.png)

The top bar has these parts, from the left:

| Part | What it shows |
|---|---|
| The repository | The target that the page shows. Click it to choose a repository or a source. |
| Released · In work | The version that the factory works on, from the settings file. The released version is Not known yet. |
| Pause | On, Off or Not known. Click the Pause button beside it to pause the factory or remove the pause. |
| Coordinator | When the coordinator last wrote a status comment. "Wrote in the last hour" means that the newest status comment is less than one hour old. |
| Problems | The count of problems that the page found in what it read. Click it to see each problem. |
| Your actions | The count of jobs that need you: each job that waits for you, and each job that is ready to merge. Click it to see each one. |
| main: CI result | The CI result of `main`. It is Not known yet: the page does not read `main` yet. |
| Connections | "every read passed", or the count of reads that are Not known. Click it to open Connections. |
| Source | Where the page reads: Start-SfApp on this PC, a snapshot file, or the demo. |

After the source, the top bar says when the page read GitHub.
In the demo, it says the date of the example data.

**The page reads again by itself.** This is true for the page of `Start-SfApp -Repository`.
The top bar says "Last read <n> seconds ago". The page waits at least 30 seconds between two reads.
It waits longer when the target has many jobs, or when no job is open.
It reads only while your browser shows the page.
If the newest read fails, the page keeps the last good view. It says that the newest read failed, and why.

**The pause in the real page.** The page does not read the pause when it opens.
So the pause shows Not known until you click Pause and choose an action.
While the action runs, the pause shows Not known. Then it shows the answer.
If you close the dialog before the answer, the pause stays Not known.
If you click **Show this repository** in the repository picker,
the pause shows Not known again.
[Coming](backlog/sf-app-pause-state-1-the-app-shows-the-pause.md): the page shows the pause when it opens.

---

## 5. The screens

The screens are in the order of the left menu.
On each screen, a box with grey lines is a part that the page cannot fill.

- **Not known yet:** the factory does not read this data yet. The box says which data is missing. Each of these parts has a work item.
- **Not known:** the page tried to read the data, and the read failed or gave a value that the page does not know. The box says why.

A screen that shows a setting names the file and the field that hold it.
**Not used by the factory yet** beside a value means that no part of the factory uses the value yet. The file must still keep its form: if a required value is missing or wrong, the factory refuses the whole file.
**Not set** means that the file leaves out a field that it may leave out.

### Live view

The Live view shows each open job at its stage.

![The Live view of the demo. Six stages from left to right: Intake, Design, Build, Review, CI and Merge. Each stage holds stations with job cards. Arrows above the stages show the jobs sent back.](images/guide/live-view.png)

- **The stages** go from left to right: Intake, Design, Build, Review, CI and Merge.
- **A station** is one place in a stage, for example "Ready, waits for a builder". Each job card shows the job ticket number, the item ID and the round.
- **Waits for you** is a station of its own in each stage. A job there waits for the owner.
- **The arrows above the stages** count the jobs that a reviewer or CI sent back to the builder.
- **The Design stage** shows "Not known yet". The step table has no design state yet, so no job can be there.
- **"Found by a worker: Not known"** means that the read holds no record of new items that a worker found.

The filter bar is above the stages:

- **View** chooses a set of filters: All jobs, Waits for you, Problems, Sent back or Risky paths.
- **Builder** shows only the jobs of one work type.
- **Version** shows "Not known yet". The page does not read the plan of versions yet.
- **The search field** finds a job in the Live view. **Clear the filters** shows every job again.
- **Arrange by** shows the jobs by stage, or by where each one runs.

On a window narrower than 1760 pixels, the tabs Flow, Your actions, Problems and Activity are under the filter bar.
On a wider window, Your actions, Problems and Activity are in a side panel beside the stages.

![The Your actions tab of the Live view. Three jobs wait for the owner. Each row shows the job, its stage, its title and the reason.](images/guide/your-actions.png)

- **Your actions** lists each job that waits for you, with its reason. It also lists each job that is ready to merge, with the merge command. Click "Open job" to open the job panel.
- **Problems** lists each thing that the page could not read, for example a job ticket with two state labels. It also lists each job whose reads failed for 2 hours.
- **Activity** lists the newest status comments and merges.

![The Problems tab of the Live view. Two problems: one job has a status block that is not valid JSON, and one job has two state labels.](images/guide/problems.png)

### Backlog

The Backlog shows each job ticket that the factory made, by its state.

![The Backlog screen of the demo. Tabs for each state, a search field, and a table of job tickets with their item, stage, round, work type and pull request.](images/guide/backlog.png)

- The tabs are To sort, Ready, In a job, Closed, Not known and All. Each tab shows its count.
- The table shows the item, the job ticket, the stage, the round, the work type and the pull request.
- Click a column name to sort the table. Use First, Previous, Next and Last to see more rows.
- **Not known yet:** the item files that have no job ticket. The page reads job tickets only. [Coming](backlog/sf-app-backlog-data-1-the-app-shows-item-files-with-no-job-ticket.md).

### Versions

The Versions screen is for the released version, the version in work, and the planned versions.

![The Versions screen of the demo. Released is Not known yet. In work is 1.1.2, from the settings file. Planned versions is Not known yet.](images/guide/versions.png)

- **In work** comes from the settings file, field `versionInWork`.
- **Not known yet:** the released versions and the plan of versions. The page reads no tags and no plan. [Coming](backlog/sf-app-versions-data-1-the-app-shows-versions-and-releases.md).
- The limits of each version are on the Version rules screen.

### Releases

Releases shows the steps of a release, from the settings file.

![The Releases screen of the demo. Three columns: the checks before the Release button, the steps in the repository, and the steps in the public repository. The Release button is off.](images/guide/releases.png)

- The stations in blue are your steps.
- The Release button is off. The page cannot start a release. Run the release workflow on GitHub.
- **Not known yet:** the checks before the Release button, and the release history. [Coming](backlog/sf-app-versions-data-1-the-app-shows-versions-and-releases.md).
- Each step shows Not known. The page does not read the state of a release yet.
- The factory starts no release step yet. It does not use the release settings.
- The page cannot change these values. The file `.factory/settings.json` in the target holds them, and the screen names each field. To change a value, change that file with a pull request.

### Repository

Repository shows the target, its open pull requests, and the public repository that each release goes to.

![The Repository screen of the demo. The factory works in contoso/example-app. Each release goes to contoso/example-app-public. A table lists six open pull requests of job tickets.](images/guide/repository.png)

- **Open pull requests of job tickets** shows each pull request, its title, the job ticket that it closes, and its CI result runs.
- **Mergeable** shows Not known. The page does not read it.
- **Not known yet:** the head of `main` and its CI result, and the branches and worktrees on your PC. [Coming](backlog/sf-app-repo-data-1-the-app-shows-main-and-the-worktrees.md).

### History

History shows each job that ended: merged, stopped or closed.

![The History screen of the demo. Five jobs ended: three merged, one stopped and one closed. The table shows the rounds, the work type, the result and the merge time.](images/guide/history.png)

- A closed job that has no Merged or Stopped label shows as Closed, with its last labels.
- **Not known yet:** the time from the start of a job to its merge. The page reads no start time. [Coming](backlog/sf-app-trends-data-1-the-app-shows-trends-and-job-times.md).

### Trends

Trends shows four counts from one read, and four charts.

![The Trends screen of the demo. Four counts: 12 open job tickets, 3 merged, 1 stopped and 3 that wait for you. Four charts show Not known yet.](images/guide/trends.png)

- The counts are the open job tickets, the merged and stopped job tickets, and the jobs that wait for you.
- **Not known yet:** each chart. A chart needs a record of each week, and the page has one read only. [Coming](backlog/sf-app-trends-data-1-the-app-shows-trends-and-job-times.md).

### Work types

Work types shows each kind of builder, reviewer, coordinator, decider and security scan in the work-type registry.

![The Work types screen of the demo. A table of builders with their product, model, where each runs, the CI runners, the open jobs, the limit and the state.](images/guide/work-types.png)

- Each row shows the product, the model, where it runs, the CI runners, the open jobs now and the limit.
- **Newest Claude Opus** means that the worker uses the newest version of that family. When Anthropic brings a newer version, the next worker uses it. The factory never changes to another family by itself.
- To lock one version, write its exact id in the field `model` of the work type, for example `claude-opus-5-6`. Write the same id in the model field of the cloud scheduled task. [The model of each task](../src/routines/README.md#the-model-of-each-task) gives the values.
- A target from before this change keeps its old model, for example Claude Opus 5.6, in `.factory/work-types.json` and in its cloud scheduled tasks. To use the newest one, write "Newest Claude Opus" in the file with a pull request, and `opus` in each task. Do both between the same two jobs. [Action 22](owner-actions.md) gives the steps.
- Each worker takes its model when it starts. So one job can have a builder on one version and a reviewer on a newer one.
- The decider uses one exact version, Claude Opus 5.6, for now. [Coming](backlog/sf-decider-action-version-1-the-pinned-claude-action-is-older-than-opus-5-6-needs.md).
- The model is a label for now. The column says "Not used by the factory yet to start a worker". The factory does not give the model to the tool yet. Each tool uses the model that is set in the tool itself. [Coming](backlog/sf-model-choice-1-the-owner-model-choice-takes-effect.md).
- **On** means that the work type is on in the registry.
- **To prove** means that no probe measured the work type yet.
- The factory does not use the product, the CI runners, who pays, or the probes of a work type yet.
- Click **Details** to open the work type panel. It shows every field of that work type, for example what you need for it, its agent file and its scripts.
- **Time limit** is the longest time for one run of a worker. The time starts when the coordinator writes the start record. A worker with no end record after that time reads as failed, and the job waits for the owner. The reason on the job ticket says what to do:
  - For a builder, make sure that it stopped, and post its end record if the job ticket has none. Then remove the label `factory:needs-owner`. If the branch has no new commit, the job waits for you again.
  - For a reviewer or a security reviewer, the job needs its verdict or a new commit on the branch. After one of them, remove the label `factory:needs-owner`. If you only remove the label, the job waits again.
- If you take a work type out of the registry while its worker runs, that worker gets a time limit of 1440 minutes.
- The page cannot change these values. The file `.factory/work-types.json` in the target holds them, and the screen names each field. To change a value, change that file with a pull request.

![The work type panel of the demo. It shows the key, the product, the model, where it runs, what it can take, who pays, the state and the limit of one work type.](images/guide/work-type-panel.png)

### Routing rules

Routing rules shows which builder gets a job.

![The Routing rules screen of the demo. Four builders in order 10, 20, 30 and 40, with what each can take. Two get jobs, and routing skips two. The complexity table under it shows the definition of simple and of complex, and where a builder of each may run. The risky paths are at the bottom.](images/guide/routing-rules.png)

- The builder with the lowest order that can take a job, and is on, gets it.
- The builder must also run where the settings file lets the job's complexity run.
- A feature goes to no builder. It waits for you.
- Routing gives a risky job only to a builder on your PC or in Anthropic's cloud. Routing never gives a risky job to a builder on a runner.
- If you set the `worker:` label of a job by hand, routing does not choose the builder. Then this check does not run.
- By default, a complex job may go to a builder on your PC or in Anthropic's cloud. A settings file of version 7 or older lets a complex job go only to your PC. The settings file can change that.
- **Can take** lists what each builder can take: a risky job, a tool that only the PC has, or a local suite run. "A risky job" shows only for a builder on your PC or in Anthropic's cloud.
- "Any job with no special need" means a job that is not risky, needs no tool that only the PC has, and needs no local suite run. The settings file must also let the complexity of the job run on that builder.
- **The complexity of a job** shows the definition of simple and of complex, and where a builder of each may run. The settings file holds them. "Not set" means that the default of the file's version applies.
- **Gets jobs** means that routing gives jobs to this builder.
- A builder that routing skips shows the reason, for example "no probe measured it, and the owner did not accept that".
- **The factory's own risky paths** always need the security pass. The settings file cannot remove one of them.
- **Risky paths, from the settings file** shows two lists. A job that changes a path of one of them gets a security pass.
- The second list names the paths that need the security pass and your layer-2 scan.
- The builders come from `.factory/work-types.json`. The complexity and the other risky paths come from `.factory/settings.json`. The page cannot change them. To change a value, change the file with a pull request.

### Version rules

Version rules shows the limits of each version, from the settings file.

![The Version rules screen of the demo. A table of four limits, each with a value for a patch version and for a minor version.](images/guide/version-rules.png)

- The factory does not use the limits yet. It proposes no version, and it checks no limit. [Coming](backlog/sf-versions-1-the-version-rule.md).
- The page cannot change these values. The file `.factory/settings.json` in the target holds them, and the screen names each field. To change a value, change that file with a pull request.

### Compute

Compute shows each place where a worker runs, and the open jobs there now.

![The Compute screen of the demo. Work types grouped by where they run: your PC, a GitHub-hosted runner, Anthropic's cloud, the factory's Azure Functions app and your own session.](images/guide/compute.png)

- The places are your PC, a GitHub-hosted runner, Anthropic's cloud, the factory's Azure Functions app and your own session.
- The aim: by default, no worker of any role runs on your PC, and your PC runs only the control panel. A new install sets no work type on your PC. Its reviewer and security reviewer run in Anthropic's cloud. You decided this on 2026-12-30. They are built, and no sandbox run proved them yet ([Coming](backlog/sf-cloud-reviewers-1-claude-reviewers-in-anthropics-cloud.md)). A builder runs on a GitHub-hosted runner, on a pool of your own runners that only build and never run CI (a private repository only), or in Anthropic's cloud. A builder never runs on a runner that runs your CI. You decided this on 2026-12-14 ([the design](design.md#where-builders-run-by-default-sf-builder-host-1)).
- A worker on your PC is a choice that you turn on. It runs with your own GitHub sign-in and rights.
- Each row shows the work type, its state, its open jobs and its limit.
- The CI runners come from the settings file, field `ciRunners`. The factory does not use them yet.
- **Not known yet:** the computers of the CI runners. The page does not read them. [Coming](backlog/sf-app-connections-data-1-the-app-checks-sign-ins-tools-and-runners.md).

### Connections

Connections shows the source that the page reads, each read with its time, and the coordinator.

![The Connections screen of the demo. Seven reads, none Not known. Each read shows its state and what the page knows.](images/guide/connections.png)

- Each row is one read: the issues, the pull requests, the CI result runs, the settings file, the work-type registry and the coordinator.
- **Not known** is its own state. It does not mean connected, and it does not mean failed.
- The page shows what GitHub said at the read time. The page of `Start-SfApp -Repository` reads again by itself. For a snapshot file, reload the page to read the file again.
- **Not known yet:** the sign-ins, the tokens and the local tools. The page checks only its own reads. [Coming](backlog/sf-app-connections-data-1-the-app-checks-sign-ins-tools-and-runners.md).

### Settings

Settings shows how much the factory does without you, from the settings file.

![The Settings screen of the demo. The pause, with its Pause button. Then the settings file: the factory merges by itself, the control issue, the owners, who makes the merge call, the version in work and more.](images/guide/settings.png)

- **The pause** is the one thing that you can change from the page. Section 7 tells you how.
- **The settings file** lists each setting with its field: for example the control issue, the owners, the trusted sources, the paid tests, and who makes the merge call.
- If who makes the merge call is not set or not decided, you merge with your merge command.
- **The factory's own risky paths** are at the bottom. They always need the security pass. The settings file cannot remove one of them.
- The limits of each version are on the Version rules screen. The complexity of a job is on the Routing rules screen.
- The factory does not use the spend limits yet. They stop nothing. [Coming](backlog/sf-spend-limit-1-the-coordinator-counts-its-runs.md).
- The page cannot change these values. The file `.factory/settings.json` in the target holds them, and the screen names each field. To change a value, change that file with a pull request.
- The Pause button works only on the page that Start-SfApp serves, and in the demo. On a snapshot file, it is off.

---

## 6. The job panel

Click a job card, a table row or "Open job" to open the job panel.
The panel opens at the side of the page. Click **Close**, or press Escape, to close it.

![The job panel of the demo for job ticket 108. It shows Your action with its reason, then Now with the stage, round, builder and item, then the checks before the merge.](images/guide/job-panel.png)

The panel has three tabs:

1. **Overview.**
   - **The steps** are Sort, Build, Review, CI and Merge. The page marks the step where the job is now. The step has the warn colour when it waits for you.
   - **Your action** shows when the job waits for you, with the reason. For a job that is ready to merge, it has the button of [Merge a job](#merge-a-job).
   - **The worker now** shows which worker runs, since when, and what happens next. It says so when nothing waits for you. If the labels of the job ticket are wrong, it says what is wrong.
   - **What happened to this job** shows each event, the newest first, with the time of your PC. A worker that ended has one line, with its duration. It shows each verdict with its findings, the CI result and the merge. It shows the CI result of the newest commit only.
   - **Open the session** opens the session of a worker in Anthropic's cloud. You must sign in to Claude. A job from an older factory has no such link.
   - **An extra session** is a session that no worker needs. It stops by itself, and you do nothing.
   - **Now** shows the stage, where the job is, the round, the builder, the models, the CI runners, the item, the risky path and the reason.
   - **Models** shows two facts for the newest worker of each kind. **Asked for** is the model of the work type. **Used** is the model that the worker had when it started. When the model is not the same as in the job before, one line says so.
   - Only a Claude worker in Anthropic's cloud says which model it used. For each other worker, and for a job from an older factory, the page says Not known.
   - Claude Code can change the model of a session after its start. The page does not show that. [Coming](backlog/sf-model-switch-record-1-a-session-that-changes-its-model-says-so.md).
   - **Checks before the merge** shows the independent review, the security pass, the CI result and the merge.
   - **On GitHub** shows the job ticket and its pull request. Before the review ends, a job has no pull request, and the page says so. Anybody can write in a pull request that it closes a job ticket. The page lists such a pull request too, and says that it is not the factory's.
2. **GitHub issue.** The labels of the job ticket, and the status comment that the coordinator wrote.
3. **Backlog file.** The item ID. The item file itself is Not known yet: the status comment holds the item ID only, not the file name.

A check can show these answers:

| Answer | What it means |
|---|---|
| SHIP | The reviewer passed the head commit. |
| PASS | The security reviewer passed the head commit. |
| Passed | The CI result passed. |
| Fix | The reviewer found something to fix. The job goes back to the builder. |
| Failed | The CI result failed. The job goes back to the builder. |
| Running | CI runs on the head commit now. |
| None yet | The check did not run yet. |
| Not needed | The job needs no security pass. |
| Merged, Not yet | The pull request is merged, or it is not merged yet. |
| Not known | The page could not read the answer. |

---

## 7. Daily tasks

### Write a backlog item

Each backlog item is one file in the `docs/backlog` folder of the target.
The file `docs/backlog/README.md` in the target tells you the full form.

1. Make a file with the name `<item-id>-<short-slug>.md`, in lower case. For example: `app-12-export-the-report.md`.
2. Write the first line: `# APP-12: export the report as a file`. The ID has upper case letters, digits and dashes, and ends in a number.
3. Write the state line: `**OPEN.** Filed <date>. Kind: code.`
4. Write the paths line: `> **Paths** | src/report.ps1, tests/report.Tests.ps1 |`. Name each file or folder that the item changes.
5. Write the needs line: `> **Needs** | none |`. Use `pc-tools` or `local-suite` when the job needs your PC.
6. Write what the item must do, in plain words.
7. Write a `## What it must prove` section. Say the test that shows the work is done.
8. Merge the file into `main` of the target.

If the paths line or the needs line is missing, the job waits for you.

### Open a job ticket

A job ticket is a GitHub issue. The factory works only on a job ticket.
The coordinator makes one job ticket for each `**OPEN.**` item file on `main`.
It does this in the run with no issue: a run after a finished CI run of the target, the hourly run, or a run of the coordinator workflow that you start with the issue `none`. It also does this when you remove the pause.
The job ticket gets the label `factory:to-sort`, and its text names the item file.
When GitHub already lists the new job ticket, the coordinator writes the job facts that the risk rules give in the same run. If not, the next run writes them.
The decider gives the other job facts, and it says if the job is for the factory. When it says yes, the coordinator moves the job to Ready. The decider workflow is not proven yet. Until you set it up and accept it, the job waits for you. The factory's docs/owner-actions.md, action 16, gives the steps.
If an issue already names the item file, and it has a `factory:` label, the coordinator makes no second job ticket.
If two item files have one item ID, the coordinator makes no job ticket for them. Give each item its own ID.
[Coming](backlog/sf-decider-1-the-decider.md): the decider sorts the job.
Until then, sort the job yourself.

1. Open the job ticket. Its title starts with the item ID.
2. Remove the label `factory:to-sort`.
3. Add the label `factory:ready`.
4. If you open a job ticket yourself, write the path of the item file once in its text, for example `docs/backlog/app-12-export-the-report.md`.
5. Add the label `scope:one-job`.
6. Add one complexity label: `complexity:simple` or `complexity:complex`. The Routing rules screen shows the definition of each.
7. If the job is risky, add the label `risk:risky`. The coordinator also adds it when the branch changes a risky path. A risky job goes only to a builder on your PC or in Anthropic's cloud. If no such builder is on, the job waits. If the job becomes risky after its builder started elsewhere, the job waits for you. Replace its `worker:` label with one of a builder on your PC or in Anthropic's cloud. If the coordinator cannot read the changed files of the branch, the job waits for you. Add the label `risk:risky`, and the security reviewer reads the branch. [Coming](backlog/sf-route-runner-host-1-a-builder-on-a-runner-takes-risky-and-complex-jobs-after-its-probe.md): a builder on a runner for a risky job.
8. If the job ticket has the label `factory:needs-owner`, remove that label last.

You can do the same with `gh`:

```powershell
gh issue create --repo <owner>/<repo> --title "<title>" --body "The spec is docs/backlog/<file>.md." --label factory:ready --label scope:one-job --label complexity:simple
```

- Do not use the label `factory:to-sort`. The decider sorts a job at To sort, and the decider is not proven yet. [Coming](backlog/sf-decider-1-the-decider.md).
- At Ready, routing chooses the work type. Then the coordinator starts the builder when the builder has room.
- You can set the `worker:` label yourself. If that work type cannot start the job, the job waits. The reason on the job ticket says why, and what to do.
  - If the work type is only off, set it on. The job then goes on by itself.
  - If the work type is not built, replace the label with the label of another builder. The job then goes on by itself.
  - For each other cause, the job waits for you. Do what the reason says, then remove the label `factory:needs-owner`.
- If you set the label of a builder in the cloud or on a runner, the job needs an item file that the factory can read. Write its path in the job ticket text. The item file needs a Paths line and a Needs line.

### Watch the jobs

1. Open the control panel with `Start-SfApp -Repository <owner>/<repo>`.
2. Open the Live view. Find each job at its stage.
3. Look at the top bar. Problems and Your actions tell you what needs you.
4. Open a job to follow it from its start to its merge.
5. Keep the page open. It reads GitHub again by itself.

**The order of a job.** The builder pushes its work to the branch of the job. The reviewer reads that branch, and the security reviewer too on a risky path. Only after they pass, the pull request opens. Then your CI runs. So your CI does not run on code that the review sends back.

- When your CI also starts on each push of a branch, it still runs in each round.
- When your CI fails after the review, the builder repairs the code. The pull request stays open, and each new push runs your CI again.
- The GitHub Copilot cloud agent opens its own pull request when it starts. So your CI can run before the review of its jobs.
- GitHub Copilot code review reads only a pull request, so it needs one before the review. The factory cannot use it as a reviewer yet. [Coming](backlog/sf-step-draft-pr-1-draft-pull-request-for-a-pr-only-reviewer.md).

**If no pull request opens.** The session of the last reviewer opens the pull request. If that session stops first, the job stays at Review. With the GitHub Actions coordinator, open the pull request yourself 15 minutes after the review:

1. Read the reason in the status comment of the job ticket. It names the branch.
2. On GitHub, open a pull request from that branch to the default branch.
3. Write the line `Closes #<issue>` in its text, with the number of the job ticket.
4. If the job ticket has the label `factory:needs-owner`, remove it.

Do not merge that pull request by hand.

### Do Your actions

Your actions are the tasks that only you can do. A job in Your actions waits for the owner, or it is ready to merge.
While a job waits for the owner, the step table does not move it.
For a job that says "Ready to merge", do [Merge a job](#merge-a-job). For each other job, do these steps.

1. Click **Your actions** in the top bar.
2. Read the reason of each job. The reason says what the factory needs from you.
3. Click "Open job" to see the job panel, or open the job ticket on GitHub.
4. Do the task on GitHub. For example: read the findings of the reviewer, or fix the item file. Some of these tasks still need a programmer ([an open work item](backlog/sf-guide-owner-tasks-1-the-user-guide-gives-the-owner-tasks-that-need-a-programmer.md)).
5. On the job ticket, remove the label `factory:needs-owner`. On screen, this label is "Waits for the owner". Remove it yourself on the GitHub page. Do not ask Claude or another account to remove it for you.
6. The coordinator reads the job again on its next run.

Some frequent reasons:

| Reason | What to do |
|---|---|
| The reviewer asked for a fix in round 3. | Round 4 never starts. Read the findings. Then stop the job, or write a new item for the rest. |
| The coordinator starts no builder. The work type has no start script on the default branch. | Add each script that the reason names to the default branch. Then remove the label. The next run reads the scripts again and starts the worker. |
| An account that is not an owner removed the label "Waits for the owner". | Read the reason after that sentence, and do its task. Then remove the label yourself on the GitHub page of the job ticket. |
| A change of the round label does not count. | Another account changed the label. On the GitHub page of the job ticket, remove each `round:` label, and close the list of labels. Then open the list again, and add the correct one. If no builder has started, add `round:1`. Then remove the label `factory:needs-owner`. |
| A change of the work type label does not count. | Another account changed the label. On the GitHub page of the job ticket, remove each `worker:` label, and close the list of labels. Then open the list again, and add the correct one. Then remove the label `factory:needs-owner`. |
| The paths line or the needs line of the item file is missing. | Add the line to the item file on `main`. Then remove the label. |
| The job ticket names no backlog item. | Write the title of the job ticket as `<ITEM-ID>: <sentence>`. Then remove the label. |
| The job ticket has two status comments, or a status comment that the coordinator cannot read. | Open the job ticket on GitHub and look at its comments. |

The page cannot act on a job yet. Act on GitHub.

### Read a job that waits for GitHub

GitHub sometimes does not answer the coordinator. After 2 hours of failed reads, the job is in **Problems**.
It is not in Your actions, because there is no task for you while GitHub does not answer.
A job that also has the label "Waits for the owner" is in both places.
Until then, the factory starts no worker and merges nothing for the job.

1. Read the reason. It says which read failed, and since when.
2. Look at Connections.

For one reason you have a task: "the coordinator could not read who changed the labels of the job ticket".
GitHub can answer, but the factory cannot tell who changed a label. Settle the labels yourself on the GitHub page of the job ticket:

1. Add the label `factory:needs-owner`. On screen, this label is "Waits for the owner".
2. Remove each `round:` label and each `worker:` label, and close the list of labels.
3. Open the list again, and add one label of each kind. Do this also if the job ticket had none.
4. Remove the label `factory:needs-owner`.

If the job is in Problems again for this reason, add an item, and close the job ticket.

### Merge a job

Today you make each merge with the merge command.
The factory does not merge by itself.

When the guard allowed a job, the job is in Your actions with "Ready to merge". Its job ticket has the label `ready-to-merge`.

1. Click **Your actions** in the top bar.
2. Click "Open job" on the row that says "Ready to merge".
3. Click "Copy the merge command". If the browser does not allow the copy, the panel shows the command. Then copy it from there.
4. Open PowerShell 7 (`pwsh`) in your folder of the factory (`software-factory`).
5. Paste the command, and press Enter.
6. Read what the command prints.

- If the row says "Ready to merge: Not known", read the reason. The page then gives no command.
- The label `ready-to-merge` is only a sign. If you set it by hand, nothing merges, and the coordinator removes it.

The command has this form:

```powershell
./tools/Merge-SfJob.ps1 -Repository <owner>/<repo> -Job <issue> -PullRequest <number>
```

- The merge command merges a job at CI only.
- The guard checks every proof for the head commit of the pull request.
- If the guard allows the merge, the command merges that exact commit. Then it moves the job ticket to Merged.
- If the guard refuses, the command prints each reason and merges nothing.
- You can run the command again. A second run finishes the labels and the status comment, and makes no second merge.
- The command merges only the branch `factory/job-<issue>` of the target. It refuses a branch from a fork.
- Before the merge, the command prints each proof: the account, the GitHub App and the link.
- If a builder can also post as that account, the command says so. Open the link and read the record.
- After the merge, the command says if `main` changed after the guard checked. Then look at CI result on `main`.

The guard can refuse for these reasons:

| The line starts with | What to do |
|---|---|
| `CI result:` | Read the line. If CI did not finish, wait for it. If CI failed, the coordinator sends the job back to the builder. |
| `Review:` | The review is not SHIP on the head commit. Wait for the reviewer. A commit after the review makes the review old. |
| `Security pass:` | The job changes a risky path. Wait for the security reviewer. |
| `Test record:` | The test record check is on. No test record proves the new tests on the head commit. Read the line. |
| `Gaming answer:` | The gaming check is on. The review does not say `solves the problem` for the head commit. Read the findings of the review. |
| `Main merged in:` | The branch does not hold the newest commit of `main`. Merge `main` into the branch. Then CI runs again. |
| `CI result on main:` | `main` itself is not green. Fix `main` first. |
| `The job waits for the owner.` | Do the task in Your actions first. |
| `The factory is paused.` | Remove the pause, or wait. |
| `Merging stopped for a release.` | Wait for the release. |
| `Version:` | The item is for another version than the version in work. Wait for that version, or change the version of the item. |
| A check name, then `Not known.` | The guard could not read a proof. Read the line. Fix the read, then run the command again. |
| `A commit came after the guard checked.` | Nothing merged. Wait for the CI result on the new head. Then run the command again. |

### Pause the factory and remove the pause

The pause stops every merge and every new worker.

![The Pause the factory dialog in the demo. It has the buttons Pause the factory and Remove the pause, and a Cancel button.](images/guide/pause-dialog.png)

1. Click **Pause** in the top bar, or on the Settings screen.
2. Click **Pause the factory**. To remove the pause, click **Remove the pause**.
3. Read the answer. It says "The pause: On", "Off" or "Not known".
4. Click **Close**.

- Start-SfApp adds the label `factory:paused` to the control issue, or removes it.
- Start-SfApp writes with the GitHub account that `gh` uses. That account must be in `owners` in the settings file.
- While the pause is on, the guard refuses every merge, and the coordinator starts no worker.
- When you remove the pause, the jobs that waited for its end go on. A job that waits for you still waits for you.
- A worker that already runs does not stop. Its result waits until you remove the pause.
- To cancel before you choose, click **Cancel** or press Escape.

---

## 8. When the page says Not known

Not known is its own answer. It is never a pass, and it is never a failure.
A job with a proof that is Not known waits for the owner.

1. Open **Connections**. Find each read that is Not known, and read its reason.
2. If GitHub did not answer, keep the page of `Start-SfApp -Repository` open. It reads again by itself, also after a first read that failed. For a snapshot file, make a new file, then reload the page.
3. If `gh` is not signed in, run `gh auth login`. Then run `Start-SfApp -Repository <owner>/<repo>` again.
4. If the settings file or the registry is Not known, check the file in the target. The reason says what is wrong.
5. If a job is Not known, open the Problems tab. For example, a job ticket can have two state labels. Remove the wrong label on GitHub.
6. If a job waits for you with the reason "Lock: Not known", 3 or more coordinator runs ended with a lock that was Not known. Open the lock issue on GitHub, and read the lock notes for the job. Then remove `factory:needs-owner` from the job ticket. After that, the coordinator counts only new lock notes.

"Not known yet" is different. It means that the factory does not read that data yet.
You cannot fix it. Each part that says Not known yet has a work item.

To check the whole target, run:

```powershell
Test-SfFactoryReady -Repository <owner>/<repo>
```

It says Passed, Missing or Not known for each part of the factory in the target.
The Settings file line names the schema version of the file. It also says if the test record check and the gaming check are on or off.
Branch protection is Passed only when the rules of the default branch require a pull request and the status check CI result, and block force pushes.
Reviewer identity is Missing when the reviewer posts as an account that a builder, the coordinator or the decider also uses.
Reviewer source is Missing when no reviewer is on, or when a reviewer that is on posts in a way that no trusted source matches. Then its verdict counts for nothing.
A reviewer on your PC gives this result with the sources that the install writes. The line says what to do. It is Not known when nobody has measured how a reviewer in that place posts.
Do not add your own login with no GitHub App as a reviewer's source. A builder on your PC posts the same way.
Decider identity is Missing when the settings file has no decider source, or when the decider posts as an account that another role also uses.
Then no comment counts as an answer of the decider, and each new job waits for you, also when all its job facts are on labels. [The owner's steps](owner-actions.md), action 16, make a decider GitHub App.
Merge identity is Passed only when GitHub lets one GitHub App alone change the default branch, and only by a pull request.
When it is Missing, any account with write access can merge past the guard. The guard is a rule of the factory, not a rule of GitHub.
Passed does not stop a worker that uses an account with admin rights on the target. That worker can change the rules or take the App's key ([the item](backlog/sf-worker-admin-token-1-a-pc-worker-can-change-the-ruleset.md)).
Worker admin rights is Passed only when the account that `gh` used for the check has no admin rights on the target.
It does not check a worker that starts with another token or another account.
When it is Missing, the account that `gh` used for the check can have admin rights on the target. A PC worker with that sign-in can then change the rules.
This line matters only while a work type on your PC is on, of any role. A new install sets no work type on your PC. An older install set the reviewer and the security reviewer on your PC. While one is on, do not make the merge GitHub App before this line is Passed. Today the check reads it for every target. [Coming](backlog/sf-worker-admin-pc-only-1-the-worker-admin-rights-line-applies-only-when-a-pc-builder-is-on.md): the line checks only a target with a work type on your PC.
Work-type scripts is Missing when a work type that is on has no start, status or stop script in the target.
The line names each work type and each path. The bootstrap writes the scripts of each work type that is on, when the factory has their templates. The factory has the templates of each worker of a new install. It has none for a Claude reviewer on your PC, so this line names its scripts when you set one on.
The line also names the Copilot cloud agent when the bootstrap ran while the line Copilot start was not Passed.
The coordinator checks the same scripts before it starts a worker. If a script is missing, no worker starts, and the job waits for you. The reason names the script and its path.
Copilot start is Passed when the Copilot cloud agent is off. When it is on, the line reads the environment `factory-copilot-start`.
It is Passed only when that environment lets only the default branch use it, and holds the secret `FACTORY_COPILOT_START_TOKEN`.
When it is Missing or Not known, the bootstrap does not write the workflow `factory-copilot-start.yml`. Your actions gives the steps for the token.
The workflow also needs the module copy in `.factory/module/`. If the bootstrap cannot read the factory module and the target has no module copy, it does not write the workflow. Your actions then says why.
You make the token and put it in the environment yourself. Never give it to the factory. [The owner's steps](owner-actions.md), action 17, give each click.
Comment limit is Passed for a private target. For a public target, it is Passed only while GitHub lets only collaborators comment.
In a public repository, any GitHub account can comment on a job ticket. To set the limit, open the Settings of the repository on GitHub, then Moderation options, then Interaction limits.
GitHub keeps the limit for at most 6 months. The line names the day when the limit ends. Set the limit again before that day. The factory does not set it.
Coordinator is also Missing when the workflow of the GitHub Actions coordinator does not name an owner or a trusted source of the settings file. When GitHub does not show the membership of that account, its comment or its new issue can fail to start a run.

---

## 9. How to stop

- **To stop all merges and all new workers:** pause the factory (section 7).
- **To stop one job:** close its job ticket on GitHub. The coordinator does no more steps for it. It removes only the start labels and `ready-to-merge` from the job ticket. Close its pull request too, if it has one.
- **To stop the control panel:** press Ctrl+C in the PowerShell window of Start-SfApp.

The control panel is only the page. When you stop it, the factory does not stop.
The coordinator keeps its runs: the Claude Code cloud scheduled task (formerly routine), or the GitHub Actions workflow.

---

## 10. Words in this guide

| Word | What it is |
|---|---|
| Target | The GitHub repository that the factory works on. In each command, `<owner>/<repo>` is the target. |
| Backlog item | One piece of work, written as one item file in `docs/backlog`. |
| Job ticket | A GitHub issue that holds one job. Its labels show the state of the job. |
| Status comment | The one comment on a job ticket that the coordinator writes again at each step. |
| Coordinator | The part that moves each job one step at a time. |
| Builder | The worker that builds the item on the job's own branch. |
| Reviewer | The worker that reads the branch and says SHIP or fix. |
| Security reviewer | The worker that reads a branch that changes a risky path. |
| Guard | Tested code that checks every proof for the exact commit before a merge. No AI model can change its rules. Until the reviewer has its own GitHub identity, a worker can write the review that the guard reads. |
| Decider | The part that sorts each new item and each piece of feedback. It gives one answer from a fixed set, or it says that it is not sure. A GitHub Actions workflow runs it. It is not proven yet, and it does nothing until you accept it. |
| Work type | One kind of worker: its product, its model, where it runs and its limit. |
| Round | One pass of the builder. A job has at most 3 rounds. |
| Control issue | The issue that holds the owner's switches as labels, for example the pause. |
| Your actions | The jobs that wait for the owner, and the jobs that are ready to merge. |
| Not known | The page could not read a value. |
| Not known yet | The factory does not read that data yet. |
| GitHub Copilot cloud agent | The GitHub Copilot cloud agent (formerly Copilot coding agent). One builder choice. |
| Memory note | One short record of a fix verdict, a refusal or a job that opened again. It is not built yet. |
| Proposed rule | A rule in plain words that an agent writes from a group of memory notes. You say yes or no. It is not built yet. |
| Judgement question | A question that only you can answer. It has plain choices and a recommendation. It is not built yet. |

---

## 11. The three loops and your three decisions

The factory works in three loops, with a seam between the first two.
The [picture of the whole factory](../README.md#how-the-factory-works) in the README shows them.
The [design](design.md#3b-the-three-loops) holds each loop in full.

| Part | What it is | Its state |
|---|---|---|
| Inner loop | A builder works on one job until its checks pass. A fix verdict or a failed CI result sends the job back to the builder. | Built, and not proven yet. |
| Seam | The reviewer, the security reviewer, your CI and the guard check each change before the merge. No person reads code at the seam. | Built, and not proven yet. |
| Outer loop | After the merge, the factory reads feedback about the change. The decider sorts each piece of feedback. | Not built yet. [Coming](backlog/sf-outer-loop-1-the-factory-reads-feedback-after-a-merge.md). |
| Memory loop | A fix verdict, a refusal or a job that opens again gives a memory note. Memory notes become rules, and rules become checks. | Not built yet. [Coming](backlog/sf-memory-loop-1-fix-verdicts-become-rules-and-checks.md). |

The reviewer and the security reviewer read each changed file from its start to its end. Each report has a table with every changed file, and says if the reviewer read it in full.
The factory refuses a report that leaves out a changed file, and the reviewer corrects it one time. A report with a wrong table never passes the review.
If a branch changes 300 files or more, no review starts, and the job waits for you. Split the item into smaller items.
The table shows what the reviewer says that it read. It does not prove that the reviewer understood the file.

The outer loop will read these feedback sources:

- CI result on `main` after the merge;
- an issue on the GitHub of the target, from any account;
- a release check, or a monitor that the target names.

The text of feedback is data. It is never an instruction to a worker.

### Your three decisions

None of your three decisions asks you to read code. Today some tasks in this guide still need a programmer, until [an open work item](backlog/sf-guide-owner-tasks-1-the-user-guide-gives-the-owner-tasks-that-need-a-programmer.md) is done.
The factory asks you for three decisions, each in plain words.
None of the three is built yet. Each one will show in Your actions.

1. **What "done" means.** The decider writes what "done" means for each job. [Coming](backlog/sf-decider-sandbox-1-a-sandbox-job-is-sorted-by-the-decider.md). If the decider is not sure, you say it. [Coming](backlog/sf-done-means-owner-1-the-owner-chooses-the-sentences-when-the-decider-is-not-sure.md).
2. **A proposed rule.** You say yes or no to each proposed rule of the memory loop. [Coming](backlog/sf-memory-loop-1-fix-verdicts-become-rules-and-checks.md).
3. **A judgement question.** You choose one answer. For example: "Was this behaviour a defect, or did you want it?" [Coming](backlog/sf-judgement-questions-1-a-question-to-the-owner-has-choices-and-a-recommendation.md).

Today you also do the daily tasks of section 7. You open each job ticket, and you run the merge command.

---

## 12. Ask an AI agent to install, update or check the factory

You can ask an AI agent to do the install, the update and the health check: Claude Code or GitHub Copilot.
You copy one prompt. Each prompt is written for both tools. No run shows it yet.

1. Open Claude Code or GitHub Copilot CLI on your PC.
2. Copy one prompt below into it.
3. Replace each `<...>` part of the prompt:
   - `<owner>/<repo>` is your repository on GitHub.
   - `<factory-owner>` is the GitHub account that has the Software Factory.
   - `<claude|copilot|both>` becomes one of its three words.

Each prompt tells the agent to read [the agent guide](agent-guide.md) first. That guide says what the agent does by itself, and what it asks you.

Each prompt tells the agent these things:

- Show you a plan before a change, and wait for your yes.
- Ask you before anything that costs money.
- Give you the steps that only you do, in plain words.
- Never read a private key or a secret value.
- Tell you at the end what is left, and say Not known for each thing that it could not read.

Coming: a run with [Claude Code](backlog/sf-agent-prompt-sandbox-1-claude-code-runs-each-prompt-in-a-sandbox-repository.md), and a run with [GitHub Copilot](backlog/sf-agent-prompt-sandbox-copilot-1-github-copilot-runs-each-prompt-in-a-sandbox-repository.md).

### Install

**Prompt: Install into a new repository**

```text
Install the Software Factory into my new GitHub repository <owner>/<repo>.
My tools: <claude|copilot|both>.
The Software Factory is the GitHub repository <factory-owner>/software-factory.
Get it, and read its file docs/agent-guide.md first.
Do only the task "Install into a new repository" of that guide.
Run only these: the tools of the Software Factory, gh for a read, and git in the folder of the Software Factory.
Show me the plan of tools/Install-SfFactory.ps1 -PlanOnly before you change anything, and wait for my yes.
Ask me before anything that costs money.
Ask me to do each of these steps myself:
- change a setting on GitHub;
- make a GitHub App;
- enter a secret;
- make a scheduled task in the Claude app.
Never read or write a private key or a secret value.
End with Test-SfFactoryReady, and tell me in plain words what is left.
```

**Prompt: Install into an existing repository**

```text
Install the Software Factory into my GitHub repository <owner>/<repo>. The repository has files.
My tools: <claude|copilot|both>.
The Software Factory is the GitHub repository <factory-owner>/software-factory.
Get it, and read its file docs/agent-guide.md first.
Do only the task "Install into an existing repository" of that guide.
Run only these: the tools of the Software Factory, gh for a read, and git in the folder of the Software Factory.
Show me the plan of tools/Install-SfFactory.ps1 -PlanOnly before you change anything, and wait for my yes.
Ask me before anything that costs money.
Ask me to do each of these steps myself:
- change a setting on GitHub;
- make a GitHub App;
- enter a secret;
- make a scheduled task in the Claude app.
Never read or write a private key or a secret value.
End with Test-SfFactoryReady, and tell me in plain words what is left.
```

### Check the factory in your repository

**Prompt: Run a health check**

```text
Check the Software Factory in my GitHub repository <owner>/<repo>.
The Software Factory is the GitHub repository <factory-owner>/software-factory.
Get it, and read its file docs/agent-guide.md first.
Do only the task "Run a health check" of that guide.
Run only these: the tools of the Software Factory, gh for a read, and git in the folder of the Software Factory. Change nothing.
Ask me before anything that costs money.
Ask me to do each of these steps myself:
- change a setting on GitHub;
- make a GitHub App;
- enter a secret;
- make a scheduled task in the Claude app.
Never read or write a private key or a secret value.
End with Test-SfFactoryReady, and tell me in plain words what is left.
```

### Update

Today the factory has no releases. So the newest release is the newest commit of the factory.

Do the update in this order:

1. Merge the update pull request, if the update made one. It holds the new copy of the module.
2. Copy the new prompt texts into your cloud scheduled tasks for the builder, the reviewer and the security reviewer. The file `src/routines/README.md` of the factory says how.

Between the two steps, no session opens the pull request of a job. With the GitHub Actions coordinator, the job waits for you 15 minutes after the review. The status comment then tells you how to open the pull request.

**Prompt: Update to the newest release**

```text
Update the Software Factory in my GitHub repository <owner>/<repo> to the newest release.
My tools: <claude|copilot|both>.
The Software Factory is the GitHub repository <factory-owner>/software-factory.
Get it, and read its file docs/agent-guide.md first.
Do only the task "Update to the newest release" of that guide.
Run only these: the tools of the Software Factory, gh for a read, and git in the folder of the Software Factory.
Show me the plan of tools/Install-SfFactory.ps1 -PlanOnly before you change anything, and wait for my yes.
Ask me before anything that costs money.
Ask me to do each of these steps myself:
- change a setting on GitHub;
- make a GitHub App;
- enter a secret;
- make a scheduled task in the Claude app.
Never read or write a private key or a secret value.
End with Test-SfFactoryReady, and tell me in plain words what is left.
```
