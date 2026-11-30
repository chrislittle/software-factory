# software-factory

The Software Factory works the backlog of one GitHub repository with AI workers.
A builder builds each backlog item on a branch, reviewers check it, CI runs, and a tested guard checks every proof before a merge.

**Who it is for.** The factory is for the owner of a GitHub repository with a backlog of item files.
The owner has Claude Code, GitHub Copilot, or both.
The owner does not need to be a programmer: the owner watches and acts from one control panel.

**What is true today (2026-11-29).**

- The factory is not finished. Its parts ran only in sandbox repositories.
- The factory does not merge by itself yet. You merge each job with the merge command.
- The owner of the factory decides the merge flow later (owner action 1 in [docs/owner-actions.md](docs/owner-actions.md)).

More to read:

- Design (authoritative): [docs/design.md](docs/design.md)
- Rules for every agent: [CLAUDE.md](CLAUDE.md) (the standing brief and the hard rules)
  and [AGENTS.md](AGENTS.md) (how work is claimed, branched, tested, reviewed and merged),
  with the topic skills in [.claude/skills](.claude/skills)
- Work items: [docs/backlog](docs/backlog). Show the board with `./tools/Update-SfBoard.ps1`.
- Checks: `./tools/Invoke-SfTests.ps1`

## How a job moves

A solid line is on `main` today. A dotted line is not on `main` yet.

```mermaid
flowchart LR
  sort["To sort"] -.->|decider| ready["Ready"]
  ready -->|coordinator starts a builder| building["Building"]
  building -->|builder end record| review["Review"]
  review -->|fix verdict| building
  review -->|SHIP: coordinator opens the pull request| ci["CI"]
  ci -->|CI result failed| building
  ci -->|you run the merge command, the guard allows| merged["Merged"]
```

- A job is a GitHub issue: the job ticket. Its label shows its state.
- The step table gives each move. The coordinator makes the move.
- A fix verdict in round 3 makes the job wait for the owner.
- The decider has no code yet.

## Quick start

1. Install PowerShell 7, `git` and `gh`. Then run `gh auth login` ([Install the tools](#install-the-tools)).
2. Run `gh repo clone <factory-owner>/software-factory`. The repository is public.
3. Choose the `-Tools` value of your team: `claude`, `copilot` or `both` ([Three kinds of team](#three-kinds-of-team)).
4. Start `pwsh` in the clone. Make a plan with no write: `./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools <claude|copilot|both> -PlanOnly`.
5. Read the plan. Then run the same command again with no `-PlanOnly`.
6. Do each line of Your actions at the end of the report.
7. Merge the bootstrap pull request in `<owner>/<repo>`.
8. Load the module: `Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1`.
9. Check the target: `Test-SfFactoryReady -Repository <owner>/<repo>`.
10. Open the control panel: `Start-SfApp -Repository <owner>/<repo>`.

`<owner>/<repo>` is your repository: the target. The factory works the backlog of the target.

## Three kinds of team

| | Claude only | Copilot only | Both |
|---|---|---|---|
| Coordinator | Claude Code cloud scheduled task (formerly routine): ran in `factory-sandbox` | GitHub Actions workflow: ran in `factory-sandbox` and `factory-sandbox-new` | the cloud scheduled task by default |
| Builder on the PC | Claude Code: proven | GitHub Copilot CLI: to prove | Claude Code: proven; GitHub Copilot CLI: to prove |
| Reviewer | Claude reviewer: proven | Copilot code review: to prove, you accept it | Claude reviewer: proven |
| Security reviewer | Claude security reviewer: proven | none: each job that needs one waits for the owner | Claude security reviewer: proven |
| Merge | you run the merge command | you run the merge command | you run the merge command |

"Proven" means that a sandbox run measured it. "To prove" means that no sandbox run measured it yet.

### What every team can do today

Every coordinator runs the same module. So each team can do these things:

- A job moves from Ready to Building, from Building to Review when the builder posts its end record, and from Review to CI when the review says SHIP (SF-STEP-INPUT-1).
- When the review says SHIP, the coordinator opens one pull request from `factory/job-<n>` to the default branch (SF-COORDINATOR-2). The job then waits at CI for the CI result.
- The guard checks the proof for the head commit when you run the merge command.

### What no team can do yet

- The coordinator gives the guard no merge proof yet (SF-COORDINATOR-GUARD-1). So the coordinator merges nothing. You merge with the merge command.
- The coordinator does not choose the work type of a job yet. A job with no work type label waits for the owner. Add the label by hand.
- The guard cannot yet prove that the reviewer wrote a SHIP verdict. A cloud scheduled task writes comments as the owner's GitHub account (SF-VERDICT-SOURCE-1).
- If the pull request of the branch is merged or closed, the coordinator opens no new one. The job waits for the owner.
- That a cloud scheduled task can open a pull request is not measured (SF-PR-OPEN-ROUTINE-1).
- The GitHub Actions coordinator workflow has read access to pull requests only. So GitHub can refuse its pull request, and the job then waits for the owner (not measured; SF-ACTIONS-HOST-PR-1).

### Claude only

```powershell
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools claude -PlanOnly
```

- The coordinator is a Claude Code cloud scheduled task. It ran live in `factory-sandbox` on 2026-11-29 (SF-COORDINATOR-1).
- In that run, two runs started at the same moment. One run moved the job from Ready to Building. The other run did nothing.
- The cloud scheduled task installs PowerShell 7.5.4 from one fixed address and checks its SHA256 hash (SF-ROUTINE-PWSH-1).
- The prompt tells the cloud scheduled task not to send a push notification. In the sandbox run, it sent none.
- Ten runs in a row, and an event during the lock, are not measured yet (SF-COORDINATOR-LIVE-1).
- The Claude Code builder on the PC, the Claude reviewer and the Claude security reviewer are proven.
- The bootstrap does not make the cloud scheduled task. Make it on claude.ai, as `src/routines/README.md` says.
  In some accounts, the claude.ai page shows the old label `Routines`
  (https://code.claude.com/docs/en/routines.md, read 2026-11-29).
- Use the prompt `src/routines/coordinator.prompt.md`. Remove every connector from the cloud scheduled task.
- The cloud scheduled task reads two repositories: this repository and the target.
- Install the Claude GitHub App on the target. You can do this when you own the target or administer it.
- You cannot install a GitHub App on a repository of another personal account.
  GitHub's page lets a person install an App only on their own account, or in an organization
  that they own or where they administer the repository
  (https://docs.github.com/en/apps/using-github-apps/installing-a-github-app-from-a-third-party, read 2026-11-29).
- The cloud scheduled task of the factory's owner read both repositories (measured 2026-11-29).
- That a cloud scheduled task of another account can read this repository is not proven (SF-ROUTINE-OTHER-ACCOUNT-1).
  If it cannot, use a copy of the factory in your own account.
- Write the number of the lock issue as `coordinator.lockIssue` in `.factory/settings.json`.
  The control issue can be the lock issue.
- The cloud scheduled task cannot make the merge call: Claude's safety check refused it. You run the merge command.

You can choose the GitHub Actions coordinator instead of the cloud scheduled task. Add
`-AcceptUnproven github-actions-coordinator`. Then the coordinator lines of Copilot only
apply to you.

### Copilot only

```powershell
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools copilot -AcceptUnproven copilot-code-review, code-scanning-release-scan -PlanOnly
```

- Without `-AcceptUnproven`, the plan stops. It names the reviewer and the release security scan.
- No sandbox probe measured Copilot code review as the reviewer (SF-TOOLS-COPILOT-2).
  You accept it knowingly.
- The coordinator is a GitHub Actions workflow in the target. The bootstrap writes it.
- The workflow does not read this repository. The bootstrap puts a copy of the module into the target.
- Four sandbox probes measured the workflow (SF-ACTIONS-HOST-1). The merge call is not measured (SF-ACTIONS-HOST-MERGE-1).
- A Copilot-only bootstrap ran in `factory-sandbox-new`. Its coordinator moved a job to Building with no Claude (SF-ACTIONS-BOOTSTRAP-1).
- Any workflow in the target can write as the account of the coordinator, `github-actions[bot]`.
- Before a builder starts, stop builders from pushing workflow files.
  If you cannot, start no builder until SF-ACTIONS-HOST-IDENTITY-1 closes this risk.
- No choice is on for the security reviewer or the layer-2 scan. Each job that needs one waits for the owner.
- The coordinator workflow has no hourly backstop by default. The bootstrap report gives the lines that add one.
- Each run uses GitHub Actions minutes. In a private repository, these minutes count against the minutes of your GitHub plan.
- The spend limits of the settings file do not cover these minutes (SF-ACTIONS-SPEND-1).

### Both

```powershell
./tools/Install-SfFactory.ps1 -Repository <owner>/<repo> -Tools both -PlanOnly
```

- Only one coordinator can be on. The bootstrap sets the Claude Code cloud scheduled task on, and the GitHub Actions workflow off.
- To choose the GitHub Actions workflow, add `-AcceptUnproven github-actions-coordinator`.
- The Claude reviewer and the Claude security reviewer are on.
- The GitHub Copilot CLI builder on the PC and the GitHub Copilot CLI decider are on. Neither is proven.
- The lines of Claude only apply to the cloud scheduled task. The lines of Copilot only apply to the GitHub Actions workflow.
- The bootstrap reads the Copilot cloud agent (formerly Copilot coding agent) from the assignees of the target. That read is to prove.

## Install the tools

The factory needs PowerShell 7 and `gh`. It needs no Azure. The clone needs `git`.

The builders and the reviewers on the PC need the tools of your team:

- A Claude team needs Claude Code on the builder PC.
- A Copilot team needs GitHub Copilot CLI on the builder PC.
- With `-Tools`, the bootstrap does not check that these tools are on the PC.
  It takes your word.

| Tool | Windows | macOS | Linux |
|---|---|---|---|
| PowerShell 7 | `winget install --id Microsoft.PowerShell --source winget` | the PKG package on the Microsoft page | the Microsoft page for your distribution |
| `gh` | `winget install --id GitHub.cli --source winget` | `brew install gh` | the GitHub CLI page for your distribution |
| `git` | `winget install --id Git.Git -e --source winget` | not verified | not verified |

The sources, each read 2026-11-29:

- PowerShell 7 on Windows: https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-windows.
  Microsoft calls WinGet the recommended way on a Windows client.
- PowerShell 7 on macOS: https://learn.microsoft.com/en-us/powershell/scripting/install/install-powershell-on-macos.
  Microsoft calls the PKG package the preferred method.
- PowerShell 7 on Linux: the same Microsoft site has one page for each distribution. This README does not name a command.
- `gh`: the files `docs/install_windows.md`, `docs/install_macos.md` and
  `docs/install_linux.md` in the repository of the GitHub CLI. Its home page is https://cli.github.com.
- `git` on Windows: https://git-scm.com/install/windows. That page says that
  the Git for Windows project does not keep the `Git.Git` WinGet package.
- `git` on macOS and Linux: this README does not name a command. See https://git-scm.com.

Then sign in with `gh auth login`. The account must have write access to the target.

Not verified: whether a clean PC shows a security warning for the factory's scripts
(SF-INSTALL-CLEAN-PC-1).

## Get the factory

- This repository is public since 2026-11-29. Anyone can clone it.
- It has no licence yet. So you can read it, but you have no right to use it (owner action 6).
- The module is not on the PowerShell Gallery yet. `Install-PSResource SoftwareFactory` does not work today.
- The owner publishes the module to the PowerShell Gallery later (SF-GALLERY-PUBLISH-1).
- Until then, clone the repository and run each command from the clone, in `pwsh`.
- Keep the clone on `main`. The bootstrap copies the module into the target only from a commit on `main`.

## The bootstrap

The bootstrap puts the factory into one repository: `./tools/Install-SfFactory.ps1 -Repository <owner>/<repo>`.

- `-Repository` names the target.
- `-Tools claude`, `-Tools copilot` or `-Tools both` names the tools of your team.
  Only the work types of those tools are on.
- `-AcceptUnproven <key>, <key>` sets a "to prove" work type on, by its key in the catalogue.
- `-PlanOnly` prints the plan and makes nothing. Always run it first.

The bootstrap never pushes to `main`, never stores a secret and never starts a worker.
It is safe to run again: a second run adds only what is missing.
If the target has no commit, the bootstrap stops. Make a first commit, then run it again.

Without `-PlanOnly`, the bootstrap makes each missing factory label. Then it opens ONE
pull request from the branch `factory/bootstrap`. If the target has no issue `Factory control`,
the bootstrap makes it at that step. The pull request holds:

- `.factory/settings.json`: the settings file of the target.
- `.factory/work-types.json`: the work-type registry, with the work types of your tools on.
- `docs/backlog/README.md`, when the target has no `docs/backlog` folder.
- The builder and reviewer agent definitions, in `.claude/agents/` and `.github/agents/`.
- A CI job named `CI result` that needs every other job, or a small CI workflow when the target has none.
- For the GitHub Actions coordinator only: `.github/workflows/factory-coordinator.yml` and
  the module copy in `.factory/module/`.

Design section 13 holds every rule of the bootstrap.

## After the bootstrap pull request is merged

Load the module from the clone first: `Import-Module ./src/SoftwareFactory/SoftwareFactory.psd1`.

**The readiness check.** `Test-SfFactoryReady -Repository <owner>/<repo>` reads the target
and writes nothing. It says Passed, Missing or Not known for each of these:

- the factory labels;
- the settings file;
- the work-type registry;
- the control issue;
- the CI result job;
- branch protection of the default branch, by a branch protection rule or a ruleset;
- the coordinator.

**The control panel.** `Start-SfApp -Repository <owner>/<repo>` serves the Software Factory
app on this PC.

- It listens on 127.0.0.1 only, on a free port. Nothing goes on a public web page.
- It needs PowerShell 7, the module and `gh`. It needs no Claude and no Azure.
- It opens the default browser. With `-NoBrowser`, it writes the address to the console.
- It stops after 60 minutes, after `-Minutes <n>`, or on Ctrl+C.
- The page has the approved layout: the Live view of the stages, the job tickets, the pull requests and the set-up screens.
- The page shows only data that it read from the target. Where it has no data, it shows "Not known yet" and the reason.
- The page can pause the factory, and remove the pause. It has no other owner action yet.

**The demo of the control panel.** See the control panel with example data before you have a target.

- Run `Start-SfApp -Demo`. It needs PowerShell 7 and the module. It needs no `gh`, no repository and no sign-in.
- Or open `src/app/demo.html` from a copy of this repository in a browser. It needs only the browser.
- Every screen says "Demo: example data. Nothing here reads or writes GitHub."
- The pause in the demo changes only the page. A reload starts the demo again.

**The merge command.** `./tools/Merge-SfJob.ps1 -Repository <owner>/<repo> -Job <issue> -PullRequest <number>`

- Today, this command is the only way a job merges.
- It runs the guard on the head commit of the pull request.
- If the guard allows the merge, it merges at that commit. If a commit came later, GitHub refuses the merge.
- If the guard refuses, it prints each reason and merges nothing.
- It merges only when `mergeCall` in the settings file on `main` is `owner-command` or `not-decided`.

## Where Your actions are

- The bootstrap report ends with Your actions: what only you can do for the target.
- The app shows Your actions in its side panel: each job that waits for the owner, with the reason.
- [docs/owner-actions.md](docs/owner-actions.md) lists the decisions that wait for the owner of this
  factory repository.

## Coming

- A user guide for a new owner (SF-USER-GUIDE-1).

## Changes to this repository

- `main` has the ruleset "protect main". Each change needs a pull request and a passing `CI result`.
- GitHub runs the workflows of a pull request from the fork of an outside contributor only after the owner approves the run.
