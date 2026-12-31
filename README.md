<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/banner-dark.svg">
  <img alt="Software Factory. It works the backlog of a GitHub repository with AI workers. You answer the judgement questions. You never review code. A tested guard checks every merge." src="docs/images/readme/banner-light.svg" width="880">
</picture>
</p>

The Software Factory works the backlog of one GitHub repository with AI workers.
Each backlog item becomes a job.
A builder builds the job on its own branch, and reviewers check it.
The pull request opens after the review, and then your CI runs on it.
A tested guard checks every proof for the exact commit before the merge.
The goal: you answer only judgement questions, and you never review code.
You watch each job in one control panel.

## How the factory works

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/factory-loops-dark.svg">
  <img alt="The Software Factory and its three loops, in one picture. The owner is above the loops. You decide three things in plain words, and you never review code: what done means for a job, yes or no to each proposed rule, and answers to judgement questions. None of the three is built yet. Three rings meet in the middle. Each ring lists its own steps. The numbers give the order of a job. The inner loop takes one job from intake to a pass. 1, Intake by the decider, from your backlog items: not built yet. 2, Job queue: built and not proven yet. Its priority, difficulty and path are not built yet. 3, Build, 4, Check and 5, Fix: built and not proven yet. Check reads what done means: built and not proven yet. The proof that the new test fails first is not built yet: no workflow runs the two test runs. The seam is where the inner ring and the outer ring meet. 6, Reviewers, with the gaming check: built and not proven yet. The weak test check is not built yet. 7, CI result and 8, Guard: built and not proven yet. 9, Merge: built and not proven yet. You run the command. The outer loop brings feedback after a merge. It is not built yet. 10, Feedback sources: CI result on main, GitHub issues and release checks. 11, The decider sorts it: the job opens again, a new item, already known, or not sure. Then a new item goes back to step 1, and a job that opens again goes back to step 2. The memory loop turns mistakes into rules. It is not built yet. A fix verdict, a guard refusal or a job that opens again shows a mistake. A memory note records the mistake. The factory proposes a rule. You say yes or no. The rule goes into the rule files. A check holds each rule. The rule files are where all three rings meet, and every worker reads them. A solid ring is built and not proven yet. A dashed ring is not built yet." src="docs/images/readme/factory-loops-light.svg" width="880">
</picture>

- The repository that the factory works on is the target. In each command, `<owner>/<repo>` is the target.
- The guard is tested code. No AI model can change its rules. The guard is a rule of the factory, not a rule of GitHub. Today a worker can merge past the guard. A GitHub ruleset that lets only the factory's merge GitHub App change your default branch closes that, but only when no worker uses an account with admin rights on the target. The reviewer has no GitHub identity of its own yet. Until it has one, a worker can write the review that the guard reads.
- The state of each job is on GitHub, in labels, issues and comments. The factory keeps no state on your PC.

The factory takes its structure and its terms from an engineering post by Anthropic.
Anthropic published the post on 2026-11-25, on [anthropic.com/research](https://www.anthropic.com/research). It was read on 2026-12-03.
The post describes one project. It is not a measurement of this factory.

- **The inner loop.** A builder works on one job until its verifiers pass. A verifier is a check that says if a result is correct.
- **The seam.** The reviewers, your CI and the guard check each change before the merge. No person reads code at the seam.
- **The outer loop.** After the merge, the factory reads feedback about the change, and the decider sorts it. [Coming](docs/backlog/sf-outer-loop-1-the-factory-reads-feedback-after-a-merge.md): it is not built yet.
- **The memory loop.** A fix verdict becomes a memory note, then a rule, then a check. [Coming](docs/backlog/sf-memory-loop-1-fix-verdicts-become-rules-and-checks.md): it is not built yet.

The seam with no person is not proven. It needs four checks. One is built and not proven yet. One is partly built. Two are not built yet:

- [Partly built](docs/backlog/sf-test-record-workflow-1-the-bootstrap-writes-the-test-record-workflow.md): a proof that the new test fails on the old code and passes on the new code. The guard's check and the code of the two test runs are built. The check is off, because the install does not write the workflow that does the test runs yet. [Coming](docs/backlog/sf-test-record-app-1-the-test-record-github-app-and-its-environment.md): the GitHub App that posts the test record.
- [Built, not proven yet](docs/backlog/sf-gaming-sandbox-1-a-fix-that-games-its-test-is-refused-in-the-sandbox.md): one reviewer says if the fix games the checks. The check is off until you set `gamingCheck` to true in the settings file.
- [Coming](docs/backlog/sf-weak-test-check-1-a-pull-request-that-weakens-a-test-is-refused-or-reviewed.md): a check finds a test assertion that a change made weaker.
- [Coming](docs/backlog/sf-check-says-where-1-a-refusal-names-the-proof-and-the-place.md): each check says where it failed.

### Your role

None of your three decisions asks you to read code. Today some tasks still need a programmer, until [SF-GUIDE-OWNER-TASKS-1](docs/backlog/sf-guide-owner-tasks-1-the-user-guide-gives-the-owner-tasks-that-need-a-programmer.md) is done.
The design gives you three decisions, each in plain words. None of the three is built yet.

1. You say what "done" means for a job, when the decider is not sure. [Coming](docs/backlog/sf-done-means-owner-1-the-owner-chooses-the-sentences-when-the-decider-is-not-sure.md).
2. You say yes or no to each proposed rule of the memory loop. [Coming](docs/backlog/sf-memory-loop-1-fix-verdicts-become-rules-and-checks.md).
3. You answer each judgement question. Each question has plain choices and a recommendation. [Coming](docs/backlog/sf-judgement-questions-1-a-question-to-the-owner-has-choices-and-a-recommendation.md).

Today you also run the merge command for each job. The guard checks every proof first.
[The design](docs/design.md#3b-the-three-loops) holds each loop in full, and what is built.

## Supported tools (summary)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/tools-dark.svg">
  <img alt="Which tool fills each role. For an owner with Claude Code: the coordinator is a Claude Code cloud scheduled task, built and not proven yet. The builders are Claude Code on your PC, proven, and a Claude Code cloud session in Anthropic's cloud, built and not proven yet. The reviewer and the security reviewer are Claude Code cloud sessions in Anthropic's cloud, both built and not proven yet. For an owner with GitHub Copilot: the coordinator is a GitHub Actions workflow in your repository, built and not proven yet. The builders are GitHub Copilot CLI on your PC and the GitHub Copilot cloud agent, both built and not proven yet. The reviewer is GitHub Copilot code review, built and not proven yet. There is no security reviewer yet, so a job on a risky path waits for you. For both owners, the decider is not built yet. For both owners, you run the merge command, and the guard checks every proof for the exact commit first." src="docs/images/readme/tools-light.svg" width="880">
</picture>

The factory works with Claude Code, with GitHub Copilot, or with both.
Each role is a choice in the work-type registry of the target.

- The aim: by default, no worker of any role runs on your PC, and your PC runs only the control panel. A new install sets no worker on your PC. The reviewer and the security reviewer of a new install run in Anthropic's cloud. They are built, and no sandbox run proved them yet. [Coming](docs/backlog/sf-cloud-reviewers-1-claude-reviewers-in-anthropics-cloud.md).
- A builder runs on one of three hosts, a choice for each repository:
  - a GitHub-hosted runner: the default for the GitHub Copilot cloud agent in a public repository;
  - a pool of your own single-use runners that only build and never run CI (a private repository only): the default for the GitHub Copilot cloud agent there;
  - Anthropic's cloud: the Claude cloud builder, on your Claude plan. It is the default Claude builder of every repository.
- A builder never runs on a runner that runs your CI. In a private repository, no builder depends on your included GitHub Actions minutes.
- A worker on your PC is a fourth choice that you turn on. It runs with your own GitHub sign-in and rights. [The design](docs/design.md#where-builders-run-by-default-sf-builder-host-1) says why.
- A second choice of Claude builder is Claude Code in a GitHub Actions job of your repository, with your Claude plan. It is not built yet. [Coming](docs/backlog/sf-action-builder-1-the-claude-code-github-action-builder.md).
- A new install gets the starter set: the work types of the first end-to-end run. These are the GitHub Actions coordinator, the decider workflow, the Claude cloud builder and the two Claude cloud reviewers. The decider workflow is not proven yet, and it runs on a public repository only. Until you set it up and accept it, each new job waits for you, also when all its job facts are on labels. It uses your Claude plan or Claude API credit, and the factory does not count that use. [The design](docs/design.md) lists the set in section 7.
- The other coordinator is a Claude Code cloud scheduled task (formerly routine). You add it with `-AcceptUnproven routines-coordinator`.
- The Claude cloud builder works in Anthropic's cloud, with your PC off. Each run of a cloud scheduled task is a [Claude Code on the web](https://code.claude.com/docs/en/claude-code-on-the-web) session. The part that starts it is built. It ran once in a sandbox repository. It is not proven end to end yet.
- The GitHub Copilot cloud agent (formerly Copilot coding agent) starts when a job ticket is assigned to it.
- An owner with both tools gets the starter set too. You add a GitHub Copilot choice with `-AcceptUnproven <key>`.
- Some choices that are not proven stay off until you accept them with `-AcceptUnproven`.

---

## Where to go

| You want to | Start at |
|---|---|
| Know what you decide, and what the factory decides | [How the factory works](#how-the-factory-works) above |
| Know if the factory fits your repository | [Supported tools](#supported-tools-summary) above, then [Scope](#scope) |
| Install it | [Install](#install) below |
| Update it | [Update the factory](#update-the-factory) |
| Do daily work with it | [Use the factory](#use-the-factory), then the [user guide](docs/user-guide.md) |
| Know how it works inside | [The architecture](docs/architecture.md), then [the design](docs/design.md) |
| Work on the factory itself | [Working on the product](#working-on-the-product) |

---

## Scope

The factory does these things:

- It works the backlog of one GitHub repository: the target.
- It builds each backlog item on its own branch, and gets it reviewed.
- It opens one pull request for each job after the review, and reads the CI result of your CI.
- Its guard checks every proof for the exact commit before a merge.

The factory does not do these things:

- It does not run, deploy or release what your repository builds.
- It does not merge by itself today. You run the merge command for each job.
- It does not push to your default branch, and it stores no secret.
- It needs no Azure.

---

## Install

The install puts the factory into your repository with one pull request.
You read a plan first, and the plan changes nothing.
You can ask an AI agent to do the install: Claude Code or GitHub Copilot.

### Ask an AI agent to install it

1. Open Claude Code or GitHub Copilot CLI on your PC.
2. Copy one prompt below into it.
3. Replace each `<...>` part of the prompt:
   - `<owner>/<repo>` is your repository on GitHub.
   - `<factory-owner>` is the GitHub account that has the Software Factory.
   - `<claude|copilot|both>` becomes one of its three words.

Each prompt tells the agent to read [the agent guide](docs/agent-guide.md) first.
Each prompt is written for both tools. No run shows it yet.

Each prompt tells the agent these things:

- Show you a plan before a change, and wait for your yes.
- Ask you before anything that costs money.
- Give you the steps that only you do, in plain words.
- Never read a private key or a secret value.

Coming: a run with [Claude Code](docs/backlog/sf-agent-prompt-sandbox-1-claude-code-runs-each-prompt-in-a-sandbox-repository.md), and a run with [GitHub Copilot](docs/backlog/sf-agent-prompt-sandbox-copilot-1-github-copilot-runs-each-prompt-in-a-sandbox-repository.md).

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

The parts below are for a person who runs the commands. The agent runs the same commands.

### What you need

- A GitHub repository with at least one commit. Your account needs write access to it.
- Claude Code, GitHub Copilot, or both.
- The plans for your choices: [which plans you need](docs/plans.md) lists each one.
- For Claude Code: the Claude GitHub App on the target. You can install it when you own or administer the target.
- Three tools on your PC:

| Tool | Windows | Other systems |
|---|---|---|
| PowerShell 7 | `winget install --id Microsoft.PowerShell --source winget` | [macOS](https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-macos); Linux: the Microsoft page for your distribution |
| GitHub CLI (`gh`) | `winget install --id GitHub.cli --source winget` | [cli.github.com](https://cli.github.com) |
| Git | `winget install --id Git.Git -e --source winget` | [git-scm.com](https://git-scm.com) |

The module is not on the PowerShell Gallery yet. [Coming](docs/backlog/sf-gallery-publish-1-the-module-on-the-powershell-gallery.md): one install from the PowerShell Gallery.
Until then, run each command from a clone of this repository.
The installed module will hold the agent guide at the same path, `docs/agent-guide.md`, in its own folder.

### What it creates, and what it costs

In the target, the install makes each of these that is missing:

- the factory labels;
- an issue named `Factory control`;
- one pull request from the branch `factory/bootstrap`. If that branch is still there after a merge commit, a later install uses the next free name, such as `factory/bootstrap-2`. After a squash merge or a rebase merge, the install opens nothing and asks you to delete the branch ([Update the factory](#update-the-factory)).

The pull request holds:

- `.factory/settings.json`: the settings file of the target;
- `.factory/work-types.json`: the work-type registry, with the choices of your tools on;
- the builder and reviewer agent definitions, in `.claude/agents/` and `.github/agents/`;
- a CI job named `CI result` that needs every other job, or a small CI workflow when the target has none;
- `docs/backlog/README.md`, when the target has no `docs/backlog` folder;
- for the GitHub Actions coordinator: its workflow, and a copy of the module in `.factory/module/`.

The install costs nothing. The work costs this:

- Each worker uses the plan of its tool: your Claude plan, or your GitHub Copilot plan.
- GitHub Copilot code review costs about $10 for each review.
- The GitHub Actions coordinator and your CI use GitHub Actions minutes. In a private repository, these minutes count against your GitHub plan.
- A builder on a GitHub-hosted runner uses GitHub Actions minutes too. They are free in a public repository. GitHub Free includes $12 of use each month for private repositories, and with no payment method GitHub blocks more use. A self-hosted runner uses no GitHub Actions minutes ([GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions), read 2026-12-14). The Claude cloud builder uses your Claude plan.
- The GitHub Copilot cloud agent uses premium requests of your Copilot plan. Its compute also uses the GitHub Actions allowance of your account ([about Copilot cloud agent](https://docs.github.com/en/copilot/concepts/agents/coding-agent/about-coding-agent), read 2026-12-14).

### The commands, if you run them yourself

```powershell
gh auth login
gh repo clone <factory-owner>/software-factory
cd software-factory
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|copilot|both> -PlanOnly
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|copilot|both>
```

Run the commands in `pwsh`. With `-Tools claude` or `both`, add `-AcceptUnproven claude-cloud-reviewer, claude-cloud-security-reviewer`. With `-Tools copilot`, add `-AcceptUnproven copilot-coding-agent, copilot-code-review, code-scanning-release-scan`.
The first run prints the plan. The second run makes the labels, the issue and the pull request.

### Then

1. Do each line of Your actions at the end of the report.
2. Merge the bootstrap pull request in the target. The report names the commit that must be its head.
3. For Claude Code: make the cloud scheduled task on claude.ai. [How to make it](src/routines/README.md).
4. For Claude Code: write the issue number of the lock issue as `coordinator.lockIssue` in `.factory/settings.json`. The control issue can be the lock issue.
5. Load the module: `Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1`.
6. Check the target: `Test-SfFactoryReady -Repository <owner>/<repo>`. It says Passed, Missing or Not known for each part.
7. Open the control panel: `Start-SfApp -Repository <owner>/<repo>`.

The install never pushes to the default branch, stores no secret and starts no worker.
You can run it again. A second run adds only what is missing.

---

## Update the factory

The factory has no releases yet. So an update takes the newest commit of the factory.
[The design](docs/design.md#15-how-the-factory-changes) says how the factory changes: its versions, its releases, and how a target gets a newer one.

### Ask an AI agent to update it

Copy this prompt into Claude Code or GitHub Copilot CLI on your PC. Replace each `<...>` part, as [Install](#ask-an-ai-agent-to-install-it) says.
The prompt tells the agent to read [the agent guide](docs/agent-guide.md) first, to show you a plan, and to wait for your yes.
Today the newest release is the newest commit of the factory.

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

### Today, if you run the commands yourself

Update your clone of the factory first. Run these commands in the clone:

```powershell
git switch main
git pull --ff-only
Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1 -Force
```

Then update the target:

- The Claude Code cloud scheduled task reads the newest commit of the factory at each run. It needs no other step. Today it does not stay on an older commit.
- The GitHub Actions coordinator runs the module copy in the target. To update that copy, run the install again from the updated clone.
- That run opens a pull request that updates the copy. It also changes a settings file of version 1 to the newest version.
- The factory does not check this pull request. Read the list of files in its description. Then merge it.
- If the report asks you to delete a branch, look at its commit first, as the report says. Delete the branch. Then run the install again.
- The Claude cloud scheduled tasks of the builder and the reviewers hold a copy of their prompt. After the merge, copy the new text into each one, as `src/routines/README.md` says.

### Coming

- [Releases](docs/backlog/sf-factory-releases-1-the-factory-has-releases.md): each one has a version, a tag and a change log.
- [A version for each target](docs/backlog/sf-factory-pin-1-the-coordinator-runs-a-named-factory-commit.md): the target names the release that it runs. The cloud scheduled task runs that release, not the newest commit.
- [A question in the app](docs/backlog/sf-factory-version-question-1-the-app-asks-about-a-newer-release.md): when a newer release is ready, the app asks if you want the update.
- [The update as a job](docs/backlog/sf-factory-update-job-1-an-agent-updates-a-target-in-one-pull-request.md): an AI agent changes the factory files of the target in one pull request. The guard checks it like any job.
- [A refusal](docs/backlog/sf-factory-version-check-1-a-run-of-another-factory-version-refuses.md): a coordinator of another version than the target names does nothing, and says why.
- [One PC for many targets](docs/backlog/sf-pc-pinned-release-1-the-pc-runs-each-write-in-the-release-of-the-targets-pin.md): your PC runs each merge with the release that the target names. An update of a target needs no step on the PC.
- [The coordinator workflow](docs/backlog/sf-actions-workflow-update-1-a-newer-template-never-reaches-the-target.md): the update also changes the coordinator workflow file. Today the install keeps the first one.
---

## Use the factory

The [user guide](docs/user-guide.md) tells you each page of the control panel and each daily task. These are the main tasks.

**Write a backlog item.** Each item is one file in the `docs/backlog` folder of the target.
The `docs/backlog/README.md` file of the target says the form of an item file.

**Start a job.** A job ticket is a GitHub issue. The coordinator makes one job ticket for each open item file, in a run after a finished CI run, the hourly run, a run you start, or when you remove the pause.
The job ticket waits at To sort. [Coming](docs/backlog/sf-decider-1-the-decider.md): the decider sorts it. Until then, you sort it yourself. [The design](docs/design.md#4-a-job-ticket) says what it holds.

**Watch the jobs.** `Start-SfApp -Repository <owner>/<repo>` serves the control panel on this PC.

- It listens on 127.0.0.1 only. Nothing goes on a public web page.
- It shows only what it read from the target. Where it has no data, it says "Not known yet" and why.
- It can pause the factory, and remove the pause.
- It stops after 60 minutes, or after `-Minutes <n>`. With `-NoBrowser`, it writes its address and opens no browser.
- To see it with example data before you have a target, run `Start-SfApp -Demo`. It needs no `gh` and no repository.
- With only a browser, open `src/app/demo.html` as a local file. Every page of the demo says that nothing reads or writes GitHub.

**Do Your actions.** Your actions are the tasks that only you can do. The control panel shows each one, with its reason.

**Merge a job.** Your actions shows a job that is ready to merge, with its merge command to copy. The command has this form:

```powershell
./tools/Merge-SfJob.ps1 -Repository <owner>/<repo> -Job <issue> -PullRequest <number>
```

- The guard checks every proof for the head commit of the pull request.
- If the guard allows the merge, the command merges that exact commit.
- If the guard refuses, the command prints each reason and merges nothing.

---

## Documentation map

| Document | What it holds |
|---|---|
| [The user guide](docs/user-guide.md) | Each page of the control panel, and each daily task of the owner |
| [Which plans you need](docs/plans.md) | The GitHub, Claude and GitHub Copilot plan that each part needs |
| [The agent guide](docs/agent-guide.md) | What an AI agent does when it installs, updates or checks the factory for you |
| [The architecture](docs/architecture.md) | What is built today: each part, where it runs, and what it reads and writes, with pictures |
| [The design](docs/design.md) | Every part and every rule of the factory. It is the authority. |
| [Owner actions](docs/owner-actions.md) | The decisions that wait for the owner of this repository |
| [Progress](docs/progress.md) | What each build session did and measured, by date |
| [Work items](docs/backlog) | One file for each piece of work, open or done |
| [Schema changes](docs/schema-changes.md) | Each change to a document schema |
| [The cloud scheduled tasks](src/routines/README.md) | How to make the Claude Code cloud scheduled task |

[The architecture](docs/architecture.md) shows each part that is built and how the parts connect.

---

## Working on the product

- [CLAUDE.md](CLAUDE.md) holds the hard rules for every change.
- [AGENTS.md](AGENTS.md) says how work is claimed, branched, tested, reviewed and merged.
- Run every check with `./tools/Invoke-SfTests.ps1` before you call a change done.
- Show the open work with `./tools/Update-SfBoard.ps1`.
- `main` has a ruleset. Each change needs a pull request and a passing `CI result`.
- GitHub runs the workflows of a pull request from an outside fork only after the owner approves the run.

[CONTRIBUTING.md](CONTRIBUTING.md) is the short guide for a contributor. [SECURITY.md](SECURITY.md) says how to report a security defect.

---

## Version

The module version is 0.1.0. The factory has no releases yet.
A target cannot name a factory version yet: each target runs the commit that its coordinator has.
[The design](docs/design.md#15-how-the-factory-changes) says how the factory takes a version, and which change gives which version.
[Coming](docs/backlog/sf-factory-releases-1-the-factory-has-releases.md): releases, each with a tag and a change log.

---

## Licence

This repository has the [MIT licence](LICENSE).
You can use, copy, change and share the factory. Keep the copyright line and the licence text in each copy.
