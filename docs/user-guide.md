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
5. [The pages](#5-the-pages)
   - [Jobs](#jobs)
   - [Backlog](#backlog)
   - [Releases](#releases)
   - [History](#history)
   - [Settings](#settings)
   - [Work types](#work-types)
   - [Rules](#rules)
   - [Merge](#merge)
   - [Safety](#safety)
   - [Spend limits](#spend-limits)
   - [CI runners](#ci-runners)
   - [Repository](#repository)
   - [Connections](#connections)
   - [Pause](#pause)
6. [One job](#6-one-job)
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

If the page could not read a value, it says "Not known", and why.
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
- Every page of the demo shows the notice "Demo: example data. Nothing here reads or writes GitHub."
- The pause in the demo changes only the page. A reload starts the demo again, with the pause off.

### Stop the control panel

- Press Ctrl+C in the PowerShell window. The page stops, and the port closes.
- If you do nothing, the page stops after the time of `-Minutes`.

---

## 3. The parts of the page

![The page Jobs of the demo. The top bar has five pages, the repository and the Pause button. The list of jobs is on the left. The job that is open is on the right.](images/guide/jobs.png)

The page has three parts:

1. **The top bar.** It opens the five pages: Jobs, Backlog, Releases, History and Settings. The number beside Jobs is the count of Your actions.
2. **The list.** It is on the left. Click a row to open it.
3. **What is open.** It is on the right. A job starts with a simple view. **Show details** adds the rest.

- Everything that opens has a way back: Close, Cancel, Back or Hide details. The Escape key does the same.
- You can use the page with the keyboard only. Tab goes to the next control, and Enter selects it.
- The page starts dark. In Settings, [Appearance](#appearance) has the light one too.

On a narrow window or a phone, the page shows the list or what is open. The button at the top goes back to the list.

![The page on a phone. One job covers the list. The button Back to all jobs is at the top. The five steps are one below the other.](images/guide/phone.png)

---

## 4. The top bar

| Part | What it does |
|---|---|
| Jobs, Backlog, Releases, History, Settings | Each one opens its page. |
| The number beside Jobs | The count of jobs that need you: each job that waits for you, and each job that is ready to merge. It is a question mark when the page could not read the jobs. |
| The repository | The name of the target that the page shows. |
| Pause | Pauses the factory, or removes the pause. It is there only on the page of Start-SfApp and in the demo. |

A band under the top bar shows only when there is something to say: the factory is paused, the newest read failed, or this is the demo.

The foot of the list says when the page read GitHub. In the demo, it says the date of the example data.
It also says the pause when that is On or Not known. Not known has its reason: "Not read yet", or "Not read after the last action".

**The page reads again by itself.** This is true for the page of `Start-SfApp -Repository`.
The foot says "Last read <n> seconds ago". The page waits at least 30 seconds between two reads.
It waits longer when the target has many jobs, or when no job is open.
It reads only while your browser shows the page. **Read again** starts a read at once.
If the newest read fails, the page keeps the last good view. A band says that the newest read failed, and why.

**The pause in the real page.** The page does not read the pause when it opens.
So the pause shows Not known until you click Pause and choose an action.
While the action runs, the pause shows Not known. Then it shows the answer.
If you close the dialog before the answer, the pause stays Not known.
[Coming](backlog/sf-app-pause-state-1-the-app-shows-the-pause.md): the page shows the pause when it opens.

---

## 5. The pages

**Not known** means that the page tried to read the data, and the read failed or gave a value that the page does not know. The page says why.
The factory does not read some data yet. The page shows no part for that data. This guide names each one, with its work item.

### Jobs

Jobs shows the work of now. The picture is in section 3.
The list has these groups, and it leaves out a group with no job:

| Group | What it holds |
|---|---|
| Your actions | Each job that waits for you, and each job that is ready to merge. "Nothing waits for you" shows when the page read the jobs and found none. |
| Problems | Each thing that the page could not read, each job whose reads failed for 2 hours, and each job whose labels and status comment do not agree. It also holds a control issue or a lock issue that has the label of a job state. |
| In work | Each job that a worker builds or reads, or that CI checks. The row says who runs, and for how long. |
| Ready | Each job that waits for a builder. |
| Not known | Each job whose state the page cannot tell, for example a job ticket with two state labels. |
| To sort | The count of job tickets that wait for the decider. The Backlog lists them. |
| Merged today, or Merged on a day | The merged jobs of the newest day that has one. History lists the days before it. |

**Find a job** is at the top of the list on Jobs, Backlog and History.
It looks in all job tickets for a name, an item ID, a number or a pull request.
It also finds a state, a builder, a round, or the words "risky path" and "Waits for you".
Click **Close**, or press Escape, to see the list again.

![The search of the demo for the word export. Three job tickets match, and each row says the job, the item and the state. A Close button is under the results.](images/guide/search.png)

### Backlog

Backlog shows the job tickets that did not start: To sort and Ready.

![The page Backlog of the demo. Two job tickets are at To sort and one is Ready. A note says that the app does not read the item files yet, and how to add work.](images/guide/backlog.png)

- The page does not show the item files that have no job ticket. It reads job tickets only. [Coming](backlog/sf-app-backlog-data-1-the-app-shows-item-files-with-no-job-ticket.md).

### Releases

Releases shows the version in work, what you do for a release, and the jobs that merged into `main`.

![The page Releases of the demo. The version in work is 1.1.2. The page says that you run the release workflow on GitHub. The values of the settings file and the steps of a release are under it.](images/guide/releases.png)

- The page cannot start a release. Run the release workflow on GitHub.
- The page does not show the released versions, the plan of versions, and the checks before a release yet. [Coming](backlog/sf-app-versions-data-1-the-app-shows-versions-and-releases.md).
- The factory starts no release step yet. It does not use the release settings.

### History

History shows each job that ended. The merged jobs are in groups by day. Then come the stopped jobs and the closed jobs.

![The page History of the demo, with Activity open. Five counts are at the top: open, waits for you, merged, stopped and closed. The newest changes are under them.](images/guide/history.png)

- **Activity** is the first row. It shows the counts of the read, and the newest changes of jobs and merges.
- A closed job that has no Merged or Stopped label shows its last labels.
- The page does not show trends, or the time from the start of a job to its merge, yet. [Coming](backlog/sf-app-trends-data-1-the-app-shows-trends-and-job-times.md).

### Settings

Settings shows how the factory is set, in ten parts. You can change two things here: the pause, and the look of the page.

- The page names the file that holds each value: `.factory/settings.json` or `.factory/work-types.json` in the target. To change a value, change that file with a pull request.
- A long list shows three values. **Show all** opens the rest in its row, and **Show fewer** closes it.
- **Not used by the factory yet** means that no part of the factory uses the value yet. The file must still keep its form: if a required value is missing or wrong, the factory refuses the whole file.
- **Not set** means that the file leaves out a field that it may leave out. A value that is not set, and that the factory does not use yet, does not show.

### Work types

Work types shows each kind of builder, reviewer, coordinator, decider and security scan in the work-type registry.

![Settings, Work types in the demo. The builders are in a table with their model, their state and their proof. The reviewers are in a second table under it.](images/guide/work-types.png)

- **Newest Claude Opus** means that the worker uses the newest version of that family. When Anthropic brings a newer version, the next worker uses it. The factory never changes to another family by itself.
- To lock one version, write its exact id in the field `model` of the work type, for example `claude-opus-5-6`. Write the same id in the model field of the cloud scheduled task. [The model of each task](../src/routines/README.md#the-model-of-each-task) gives the values.
- A target from before this change keeps its old model, for example Claude Opus 5.6, in `.factory/work-types.json` and in its cloud scheduled tasks. To use the newest one, write "Newest Claude Opus" in the file with a pull request, and `opus` in each task. Do both between the same two jobs. [Action 22](owner-actions.md) gives the steps.
- Each worker takes its model when it starts. So one job can have a builder on one version and a reviewer on a newer one.
- The decider uses one exact version, Claude Opus 5.6, for now. [Coming](backlog/sf-decider-action-version-1-the-pinned-claude-action-is-older-than-opus-5-6-needs.md).
- The model is a label for now. The factory does not give the model to the tool yet. Each tool uses the model that is set in the tool itself. [Coming](backlog/sf-model-choice-1-the-owner-model-choice-takes-effect.md).
- **On** means that the work type is on in the registry.
- **To prove** means that no probe measured the work type yet.

Click a work type to open it in place. It shows each value, for example where it runs, its CI runners, what it can take, its limit and its open jobs.

![One work type of the demo, open in place. It shows the name, the key, the product, the model, where it runs, the CI runners, what it can take, the order and the limits.](images/guide/work-type.png)

- The factory does not use the product, the CI runners, who pays, or the probes of a work type yet.
- **Time limit** is the longest time for one run of a worker. The time starts when the coordinator writes the start record. A worker with no end record after that time reads as failed, and the job waits for the owner. The reason on the job ticket says what to do:
  - For a builder, make sure that it stopped, and post its end record if the job ticket has none. Then remove the label `factory:needs-owner`. If the branch has no new commit, the job waits for you again.
  - For a reviewer or a security reviewer, the job needs its verdict or a new commit on the branch. After one of them, remove the label `factory:needs-owner`. If you only remove the label, the job waits again.
- If you take a work type out of the registry while its worker runs, that worker gets a time limit of 1440 minutes.

**Where the workers run.** The places are your PC, a GitHub-hosted runner, Anthropic's cloud, the factory's Azure Functions app and your own session.

- The aim: by default, no worker of any role runs on your PC, and your PC runs only the control panel. A new install sets no work type on your PC. Its reviewer and security reviewer run in Anthropic's cloud. You decided this on 2026-12-30. They are built, and no sandbox run proved them yet ([Coming](backlog/sf-cloud-reviewers-1-claude-reviewers-in-anthropics-cloud.md)). A builder runs on a GitHub-hosted runner, on a pool of your own runners that only build and never run CI (a private repository only), or in Anthropic's cloud. A builder never runs on a runner that runs your CI. You decided this on 2026-12-14 ([the design](design.md#where-builders-run-by-default-sf-builder-host-1)).
- A worker on your PC is a choice that you turn on. It runs with your own GitHub sign-in and rights.

### Rules

Rules shows which builder gets a job, the complexity of a job, and the limits of each version.

![Settings, Rules in the demo. Four builders in order 10, 20, 30 and 40, with what each can take. Two get jobs, and routing skips two. The complexity of a job is under them.](images/guide/rules.png)

**Routing rules**

- The builder with the lowest order that can take a job, and is on, gets it.
- The builder must also run where the settings file lets the job's complexity run.
- A feature goes to no builder. It waits for you.
- Routing gives a risky job only to a builder on your PC or in Anthropic's cloud. Routing never gives a risky job to a builder on a runner.
- If you set the `worker:` label of a job by hand, routing does not choose the builder. Then this check does not run.
- By default, a complex job may go to a builder on your PC or in Anthropic's cloud. A settings file of version 7 or older lets a complex job go only to your PC. The settings file can change that.
- **It can take** lists what each builder can take: a risky job, a tool that only the PC has, or a local suite run. "A risky job" shows only for a builder on your PC or in Anthropic's cloud.
- "Any job with no special need" means a job that is not risky, needs no tool that only the PC has, and needs no local suite run. The settings file must also let the complexity of the job run on that builder.
- **Gets jobs** means that routing gives jobs to this builder.
- A builder that routing skips shows the reason, for example "no probe measured it, and the owner did not accept that".

**Complexity of a job** shows the definition of simple and of complex, and where a builder of each may run. "Not set" means that the default of the file's version applies.

**Version rules** shows the limits of a patch version and of a minor version. The factory does not use the limits yet. It proposes no version, and it checks no limit. [Coming](backlog/sf-versions-1-the-version-rule.md).

### Merge

Merge shows who merges, who makes the merge call, and the number of rounds of a job.

![Settings, Merge in the demo. The owner merges. Who makes the merge call is not decided. A job has three rounds.](images/guide/merge.png)

- If who makes the merge call is not set or not decided, you merge with your merge command.

### Safety

Safety shows the control issue, the owners, the trusted sources, the risky paths and two checks of the guard.

![Settings, Safety in the demo. The control issue, the owners, the trusted sources, two lists of risky paths, the gaming check and the test record check.](images/guide/safety.png)

- A job that changes a path of one of the two lists gets a security pass. The second list names the paths that also need your Claude Security scan.
- **The factory's own risky paths** always need the security pass. The settings file cannot remove one of them.

### Spend limits

Spend limits shows each limit of the settings file.

![Settings, Spend limits in the demo. The paid tests, the Copilot code reviews at Max, the Claude API limit, the Azure limit, the cloud scheduled task runs and the limit of paid tests.](images/guide/spend-limits.png)

- The factory does not use the spend limits yet. They stop nothing. [Coming](backlog/sf-spend-limit-1-the-coordinator-counts-its-runs.md).
- One exception: with 0 for the Claude API, the decider starts no model with an API key.

### CI runners

CI runners shows the runners that the settings file names, with the names that GitHub uses.

![Settings, CI runners in the demo. The runners for CI are Standard GitHub-hosted runners with the label ubuntu-latest.](images/guide/ci-runners.png)

- The factory does not use the field `ciRunners` yet.
- The page does not show the machines of the CI runners yet. [Coming](backlog/sf-app-connections-data-1-the-app-checks-sign-ins-tools-and-runners.md).

### Repository

Repository shows the target, the public repository that the settings file names for a release, and the open pull requests of job tickets.

![Settings, Repository in the demo. The target is contoso/example-app. The public repository is contoso/example-app-public. Three open pull requests are under them.](images/guide/repository.png)

- Each pull request shows its title, the job that it closes, and its CI result runs. Click the job to open it.
- The page does not show these yet: if a pull request can merge, the head of `main` and its CI result, and the branches and worktrees on your PC. [Coming](backlog/sf-app-repo-data-1-the-app-shows-main-and-the-worktrees.md).

### Connections

Connections shows each read of GitHub, and the coordinator.

![Settings, Connections in the demo. Each read says Example data. The coordinator wrote in the last hour.](images/guide/connections.png)

- The line at the top says when the page read GitHub. Each row is one read: the issues, the pull requests, the CI result runs, the settings file, the work-type registry and the coordinator.
- **Coordinator** says when it last wrote on a job ticket. "Wrote in the last hour" means less than one hour before the read.
- **Not known** is its own state. It does not mean connected, and it does not mean failed.
- The list says how many reads passed, and "pause not read" while nobody read the pause.
- The page shows what GitHub said at the read time. For a snapshot file, reload the page to read the file again.
- The page does not show the sign-ins, the tokens and the local tools yet. It checks only its own reads. [Coming](backlog/sf-app-connections-data-1-the-app-checks-sign-ins-tools-and-runners.md).

### Pause

Pause shows the pause, and has its button. Section 7 tells you [how to use it](#pause-the-factory-and-remove-the-pause).
On a snapshot file, there is no button.

### Appearance

Appearance has three choices: **Light**, **Dark** and **Match this PC**.
The app starts in Dark. Match this PC uses the light or dark setting that your browser gives.
The browser keeps your choice for the next start. If it does not keep it, the page says so.

![Settings, Appearance in the demo, in the light look. The three choices are Light, Dark and Match this PC. Light is selected.](images/guide/appearance.png)

---

## 6. One job

Click a job in a list to open it. The simple view has these parts:

- **The steps** are Sort, Build, Review, CI and Merge. The page marks the step where the job is now. The step is amber when it waits for you. The boxes of Review, CI and Merge show the answer of that step. The answer is about the newest commit.
- **Your action** shows when the job waits for you, with the reason. For a job that is ready to merge, it has the button of [Merge a job](#merge-a-job).
- **What is wrong** shows when the page cannot read a part of the job, or when the labels of the job ticket are wrong.
- **Why the job stopped** shows the reason of a stopped job.
- **The worker now** shows which worker runs, since when, and what happens next. It does not show when no worker runs and the job waits for you.
- **What happened** shows each event in one line, the newest first, with the time of your PC. A worker that ended has one line, with its duration. It shows the CI result of the newest commit only.

Click a line to open it, and click it again to close it. More than one line can be open.
An open line shows the findings, the tests, the commit, the model and the links.

- **Open the cloud session** opens the session of a worker in Anthropic's cloud. You must sign in to Claude. A job from an older factory has no such link.
- **An extra cloud session** is a session that no worker needs. It stops by itself, and you do nothing.

![One job of the demo. The step Review waits for the owner. In What happened, the line of a FIX FIRST verdict is open and shows its findings.](images/guide/event.png)

**Show details** adds two parts under What happened:

![The details of one job of the demo. Details has eight facts in two columns. On GitHub has the job ticket and the pull request.](images/guide/job-details.png)

- **Details** shows the builder, the reviewer, the models, the round, the CI runners, the risky path and the security pass.
- **Model asked for** is the model of the work type. **Model used** is the model that the worker had when it started. When the builder and the reviewer do not have the same model, the page names both. When a model is not the same as in the job before, one line says so.
- Only a Claude worker in Anthropic's cloud says which model it used. For each other worker, and for a job from an older factory, the page says Not known.
- Claude Code can change the model of a session after its start. The page does not show that. [Coming](backlog/sf-model-switch-record-1-a-session-that-changes-its-model-says-so.md).
- **On GitHub** shows the job ticket, its pull request and the CI workflow run. Before the review ends, a job has no pull request, and the page says so. Anybody can write in a pull request that it closes a job ticket. The page lists such a pull request too, and says that it is not the factory's.

A step box, or the fact **Security pass**, can show these answers:

| Answer | What it means |
|---|---|
| SHIP | The reviewer passed the head commit. |
| PASS | The security reviewer passed the head commit. |
| Passed | The CI result passed. |
| FIX FIRST | The reviewer or the security reviewer found something to fix. The job goes back to the builder. |
| Failed | The CI result failed. The job goes back to the builder. |
| New review needed | The branch has a newer commit than the last review. |
| New CI run needed | The branch has a newer commit than the last CI result, and no CI run for it. |
| New security pass needed | The branch has a newer commit than the last security pass. |
| Last answer: | The answer is from before. The job stopped, or the page could not read the newest commit. |
| Now | This step runs now. |
| Waits for you | The job waits for you at this step. |
| Not yet | The step did not start. |
| None yet | The security reviewer gave no answer yet. |
| Not needed | The job needs no security pass. |
| Merged | The pull request is merged. |
| Not known | The page could not read the answer, or has no proof of it. |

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
6. Add one complexity label: `complexity:simple` or `complexity:complex`. Settings, Rules shows the definition of each.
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
2. Look at the list of Jobs. Your actions and Problems are at the top, and tell you what needs you.
3. In work shows each job that a worker or CI has now.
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

1. Open **Jobs**. Your actions is the first group of the list.
2. Click a job. Your action gives the reason. The reason says what the factory needs from you.
3. Click "Open the job ticket on GitHub".
4. Do the task on GitHub. For example: read the findings of the reviewer, or fix the item file. Some of these tasks still need a programmer ([an open work item](backlog/sf-guide-owner-tasks-1-the-user-guide-gives-the-owner-tasks-that-need-a-programmer.md)).
5. On the job ticket, remove the label `factory:needs-owner`. In the page, this label is "Waits for you". Remove it yourself on the GitHub page. Do not ask Claude or another account to remove it for you.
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
A job that also waits for you is in both places.
Until then, the factory starts no worker and merges nothing for the job.

1. Read the reason. It says which read failed, and since when.
2. Look at Connections, in Settings.

For one reason you have a task: "the coordinator could not read who changed the labels of the job ticket".
GitHub can answer, but the factory cannot tell who changed a label. Settle the labels yourself on the GitHub page of the job ticket:

1. Add the label `factory:needs-owner`. In the page, this label is "Waits for you".
2. Remove each `round:` label and each `worker:` label, and close the list of labels.
3. Open the list again, and add one label of each kind. Do this also if the job ticket had none.
4. Remove the label `factory:needs-owner`.

If the job is in Problems again for this reason, add an item, and close the job ticket.

### Merge a job

Today you make each merge with the merge command.
The factory does not merge by itself.

When the guard allowed a job, the job is in Your actions with "Ready to merge". Its job ticket has the label `ready-to-merge`.

1. Open **Jobs**. Your actions is the first group of the list.
2. Click the row that says "Ready to merge".
3. Click "Copy the merge command". If the browser does not allow the copy, the page shows the command in a field. Then copy it from there.
4. Open PowerShell 7 (`pwsh`) in your folder of the factory (`software-factory`).
5. Paste the command, and press Enter.
6. Read what the command prints.

- If the row says "Ready to merge: Not known", read the reason. The page then gives no command. Click **Read again**. For a snapshot file, reload the page. Do not merge the pull request on GitHub: the guard does not check that merge.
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

While the pause is on, the factory starts no new worker and merges nothing.

![The Pause the factory dialog in the demo. It has the buttons Pause the factory and Remove the pause, and a Cancel button.](images/guide/pause-dialog.png)

1. Click **Pause** in the top bar, or in Settings.
2. Click **Pause the factory**. To remove the pause, click **Remove the pause**.
3. Read the answer. It says "The pause: On", "Off" or "Not known".
4. Click **Close**.

- Start-SfApp adds the label `factory:paused` to the control issue, or removes it.
- Start-SfApp writes with the GitHub account that `gh` uses. That account must be in `owners` in the settings file. If it is not, the answer says so, and nothing changes.
- When you remove the pause, the jobs that waited for its end go on. A job that waits for you still waits for you.
- A worker that already runs does not stop. Its result waits until you remove the pause.
- To cancel before you choose, click **Cancel** or press Escape.
- While the page knows that the factory is paused, a band under the top bar says so. It has the button **Remove the pause**.

![The page Jobs of the demo while the factory is paused. A band under the top bar says it, and has the button Remove the pause.](images/guide/paused.png)

---

## 8. When the page says Not known

Not known is its own answer. It is never a pass, and it is never a failure.
A job with a proof that is Not known waits for the owner.

1. Open **Settings**, then **Connections**. Find each read that is Not known, and read its reason.
2. If GitHub did not answer, keep the page of `Start-SfApp -Repository` open. It reads again by itself, also after a first read that failed. For a snapshot file, make a new file, then reload the page.
3. If `gh` is not signed in, run `gh auth login`. Then run `Start-SfApp -Repository <owner>/<repo>` again.
4. If the settings file or the registry is Not known, check the file in the target. The reason says what is wrong.
5. If a job is Not known, open it. What is wrong says why. For example, a job ticket can have two state labels. Remove the wrong label on GitHub.
6. If a job waits for you with the reason "Lock: Not known", 3 or more coordinator runs ended with a lock that was Not known. Open the lock issue on GitHub, and read the lock notes for the job. Then remove `factory:needs-owner` from the job ticket. After that, the coordinator counts only new lock notes.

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
| Reviewer | The worker that reads the branch and says SHIP or FIX FIRST. |
| Security reviewer | The worker that reads a branch that changes a risky path. |
| Guard | Tested code that checks every proof for the exact commit before a merge. No AI model can change its rules. Until the reviewer has its own GitHub identity, a worker can write the review that the guard reads. |
| Decider | The part that sorts each new item and each piece of feedback. It gives one answer from a fixed set, or it says that it is not sure. A GitHub Actions workflow runs it. It is not proven yet, and it does nothing until you accept it. |
| Work type | One kind of worker: its product, its model, where it runs and its limit. |
| Round | One pass of the builder. A job has at most 3 rounds. |
| Control issue | The issue that holds the owner's switches as labels, for example the pause. |
| Your actions | The jobs that wait for the owner, and the jobs that are ready to merge. |
| Not known | The page could not read a value. |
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
