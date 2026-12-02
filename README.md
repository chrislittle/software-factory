<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/banner-dark.svg">
  <img alt="Software Factory. It works the backlog of a GitHub repository with AI workers. A person approves what matters. A tested guard checks every merge." src="docs/images/readme/banner-light.svg" width="880">
</picture>
</p>

The Software Factory works the backlog of one GitHub repository with AI workers.
Each backlog item becomes a job.
A builder builds the job on its own branch, and reviewers check it.
Your CI runs on the pull request.
A tested guard checks every proof for the exact commit before the merge.
A person approves what matters, and watches each job in one control panel.

## How a job moves

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/job-flow-dark.svg">
  <img alt="How a job moves, in five steps. 1, Intake: you write a backlog item file, and a job ticket, a GitHub issue, holds the job. Coming: the decider sorts each new item. 2, Build: a builder builds the item on the job's own branch and pushes it. 3, Review: a reviewer checks the branch, and a security reviewer checks a risky path. A fix verdict sends the job back to the builder, for at most 3 rounds. 4, CI: the coordinator opens the pull request, and your CI gives its CI result. If the CI result failed, the job goes back to the builder. 5, Merge: the guard checks every proof for the exact commit, and you run the merge command. The coordinator moves each job one step at a time. The label on the job ticket shows its step." src="docs/images/readme/job-flow-light.svg" width="880">
</picture>

- The repository that the factory works on is the target. In each command, `<owner>/<repo>` is the target.
- The guard is tested code. No AI model can change its rules. The reviewer has no GitHub identity of its own yet. Until it has one, a worker can write the review that the guard reads.
- The state of each job is on GitHub, in labels, issues and comments. The factory keeps no state on your PC.

## Supported tools (summary)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/readme/tools-dark.svg">
  <img alt="Which tool fills each role. For an owner with Claude Code: the coordinator is a Claude Code cloud scheduled task, built and not proven yet. The builders are Claude Code on your PC, proven, and a Claude Code cloud session in Anthropics cloud, not built yet. The reviewer is the Claude Code reviewer agent, proven. The security reviewer is the Claude Code security reviewer agent, proven. For an owner with GitHub Copilot: the coordinator is a GitHub Actions workflow in your repository, built and not proven yet. The builders are GitHub Copilot CLI on your PC and the GitHub Copilot cloud agent, both built and not proven yet. The reviewer is GitHub Copilot code review, built and not proven yet. There is no security reviewer yet, so a job on a risky path waits for you. For both owners, the decider is not built yet. For both owners, you run the merge command, and the guard checks every proof for the exact commit first." src="docs/images/readme/tools-light.svg" width="880">
</picture>

The factory works with Claude Code, with GitHub Copilot, or with both.
Each role is a choice in the work-type registry of the target.

- The Claude Code coordinator is a Claude Code cloud scheduled task (formerly routine).
- The Claude cloud builder works in Anthropic's cloud, with your PC off. Each run of a cloud scheduled task is a [Claude Code on the web](https://code.claude.com/docs/en/claude-code-on-the-web) session. The part that starts it is not built yet.
- The GitHub Copilot cloud agent (formerly Copilot coding agent) starts when a job ticket is assigned to it.
- An owner with both tools gets the Claude Code choices, and the GitHub Copilot CLI builder too.
- Some choices that are not proven stay off until you accept them with `-AcceptUnproven`.

---

## Where to go

| You want to | Start at |
|---|---|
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
- It opens one pull request for each job, and reads the CI result of your CI.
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

### What you need

- A GitHub repository with at least one commit. Your account needs write access to it.
- Claude Code, GitHub Copilot, or both.
- For Claude Code: the Claude GitHub App on the target. You can install it when you own or administer the target.
- Three tools on your PC:

| Tool | Windows | Other systems |
|---|---|---|
| PowerShell 7 | `winget install --id Microsoft.PowerShell --source winget` | [macOS](https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-macos); Linux: the Microsoft page for your distribution |
| GitHub CLI (`gh`) | `winget install --id GitHub.cli --source winget` | [cli.github.com](https://cli.github.com) |
| Git | `winget install --id Git.Git -e --source winget` | [git-scm.com](https://git-scm.com) |

The module is not on the PowerShell Gallery yet. [Coming](docs/backlog/sf-gallery-publish-1-the-module-on-the-powershell-gallery.md): one install from the PowerShell Gallery.
Until then, run each command from a clone of this repository.

### What it creates, and what it costs

In the target, the install makes each of these that is missing:

- the factory labels;
- an issue named `Factory control`;
- one pull request from the branch `factory/bootstrap`.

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

### The commands

```powershell
gh auth login
gh repo clone <factory-owner>/software-factory
cd software-factory
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|copilot|both> -PlanOnly
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|copilot|both>
```

Run the commands in `pwsh`. With `-Tools copilot`, add `-AcceptUnproven copilot-code-review, code-scanning-release-scan`.
The first run prints the plan. The second run makes the labels, the issue and the pull request.

### Then

1. Do each line of Your actions at the end of the report.
2. Merge the bootstrap pull request in the target.
3. For Claude Code: make the cloud scheduled task on claude.ai. [How to make it](src/routines/README.md).
4. For Claude Code: write the issue number of the lock issue as `coordinator.lockIssue` in `.factory/settings.json`. The control issue can be the lock issue.
5. Load the module: `Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1`.
6. Check the target: `Test-SfFactoryReady -Repository <owner>/<repo>`. It says Passed, Missing or Not known for each part.
7. Open the control panel: `Start-SfApp -Repository <owner>/<repo>`.

The install never pushes to the default branch, stores no secret and starts no worker.
You can run it again. A second run adds only what is missing.

---

## Update the factory

Update your clone of the factory first. Run these commands in the clone:

```powershell
git switch main
git pull --ff-only
Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1 -Force
```

Then update the target:

- The Claude Code cloud scheduled task reads the factory at each run. It needs no other step.
- The GitHub Actions coordinator runs the module copy in the target. To update that copy, run the install again from the updated clone.
- That run opens a pull request that updates the copy. Merge it.
- If the report asks you to delete the branch `factory/bootstrap`, delete it. Then run the install again.

[Coming](docs/backlog/sf-actions-workflow-update-1-a-newer-template-never-reaches-the-target.md): the install also updates the coordinator workflow file. Today it keeps the first one.

---

## Use the factory

The [user guide](docs/user-guide.md) tells you each screen of the control panel and each daily task. These are the main tasks.

**Write a backlog item.** Each item is one file in the `docs/backlog` folder of the target.
The `docs/backlog/README.md` file of the target says the form of an item file.

**Start a job.** A job ticket is a GitHub issue. [Coming](docs/backlog/sf-intake-1-intake-makes-a-job-ticket-for-each-item-file.md): intake makes a job ticket from each item file.
Until then, open the job ticket yourself. [The design](docs/design.md#4-a-job-ticket) says what it holds.

**Watch the jobs.** `Start-SfApp -Repository <owner>/<repo>` serves the control panel on this PC.

- It listens on 127.0.0.1 only. Nothing goes on a public web page.
- It shows only what it read from the target. Where it has no data, it says "Not known yet" and why.
- It can pause the factory, and remove the pause.
- It stops after 60 minutes, or after `-Minutes <n>`. With `-NoBrowser`, it writes its address and opens no browser.
- To see it with example data before you have a target, run `Start-SfApp -Demo`. It needs no `gh` and no repository.
- With only a browser, open `src/app/demo.html` as a local file. Every demo screen says that nothing reads or writes GitHub.

**Do Your actions.** Your actions are the tasks that only you can do. The control panel shows each one, with its reason.

**Merge a job.** Run the merge command:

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
| [The user guide](docs/user-guide.md) | Each screen of the control panel, and each daily task of the owner |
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

[Coming](docs/backlog/sf-sharing-files-1-licence-security-and-contributing.md): a CONTRIBUTING.md and a SECURITY.md.

---

## Version

The module version is 0.1.0. The factory has no releases yet.
[Coming](docs/backlog/sf-factory-releases-1-the-factory-has-releases.md): releases, each with a tag and a change log.

---

## Licence

This repository has no licence yet.
You can read it, but you have no right to use it.
[Coming](docs/backlog/sf-sharing-files-1-licence-security-and-contributing.md): a licence, which the owner chooses.
