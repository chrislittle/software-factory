# Software Factory: design

Status: agreed design, 2026-11-28; revised 2026-11-29 (the factory names no
target, any set of tools, and a bootstrap: design rule 10, section 3a and
section 13); revised again 2026-11-29 with the decisions of the architecture
review (section 14, SF-ARCH-REVIEW-1); revised 2026-12-03 with the three
loops and the owner's role (section 3b, SF-LOOPS-DESIGN-1); revised
2026-12-04 with how the factory changes (section 15, SF-FACTORY-EVOLVE-1),
and with how an AI agent installs, updates and checks the factory (section
16, SF-AGENT-INSTALL-1). Revised 2026-12-04 with the merges of pull
requests 75 to 86: section 3a (new Claude features), section 3b (what
"done" means, the test record, the gaming check), section 4 (what "done"
means on the job ticket), section 4b and section 6 (the decider orders and
routes the job queue), section 5 (the test record and the gaming answer in
Merging), section 7 (the cloud worker start, its sandbox run and its test
tools), section 11, section 14.9 (one picture of the factory), section 15
and section 16.
Revised 2026-12-14 with the owner's decision on where builders run: never
on the owner's PC by default, and on one of three hosts that the target
chooses: a GitHub-hosted runner, a builder-only runner pool of the owner
(never a CI runner), or Anthropic's cloud (design rule 2; section 7, Where builders run by default;
SF-BUILDER-HOST-1).
Revised 2026-12-30 with the owner's decision that the Claude reviews run in
Anthropic's cloud (design rule 2; section 5, How a Claude cloud reviewer
works; section 12; SF-CLOUD-REVIEWERS-1).
Revised 2026-12-30 with the owner's decision that the effort level of
Copilot code review is a choice of the owner (section 5, A reviewer that
reads only a pull request; section 12; SF-MODEL-CHOICE-1).
Every part is proven in the sandbox repositories before it touches a real
repository (section 10).

## How a job moves

1. The owner writes a backlog item file in the target's `docs/backlog`.
2. Intake makes a job ticket (a GitHub issue) for the item, and the decider sorts it.
3. The coordinator starts a builder of the work type that the routing rules choose.
4. The builder builds the item on the job's own branch and pushes it. It opens no pull request.
5. The coordinator starts the reviewer, and the security reviewer on a risky path. They read the branch.
6. A fix verdict sends the job back to the builder, for at most 3 rounds.
7. After a SHIP verdict, and a CLEAN verdict on a risky path, the pull request opens. The session of the last reviewer opens it with one command of the factory (section 14.5). The job goes to CI.
8. The target's CI runs, for the first time on the pull request. Its last job, `CI result`, gives one answer.
9. The guard reads the proof for the exact head commit.
10. If every proof passes, the merge call names that commit, and GitHub merges.
11. The merge closes the job ticket and marks the item DONE.
12. The owner watches each step in the app and acts only in Your actions.

The steps are parts of three loops (section 3b). Steps 3, 4 and 6 are the
inner loop. Steps 5 and 7 to 10 are the seam. The outer loop and the memory
loop start after step 11. They are not built (SF-OUTER-LOOP-1,
SF-MEMORY-LOOP-1).

## The pictures

A solid line is built on `main` (2026-11-29). A dotted line is on an open
branch, or is not built yet.

**The system map, as built.**

```mermaid
flowchart LR
  owner([Owner])
  github[("GitHub: job tickets, labels, comments, pull requests")]
  coordinator["Coordinator: a Claude Code cloud scheduled task"]
  guard["Guard: tested code"]
  workers["Builders and reviewers"]
  ci["The target's CI: CI result"]
  merge["Merge command on the owner's PC"]
  snapshot["Snapshot file, from Export-SfAppSnapshot"]
  app["App: a Claude artifact"]
  owner -->|labels on the control issue| github
  owner --> merge
  merge --> guard
  merge -->|merge at the checked commit| github
  github -.->|events and the hourly run| coordinator
  coordinator -.->|labels, status comment, start record| github
  coordinator -.-> guard
  workers -->|branch and verdict comment| github
  ci -->|CI result| github
  snapshot -->|reads with gh| github
  app -->|reads| snapshot
```

**The job flow, as built.** The step table (`Get-SfNextStep`) gives every
move below. The decider has no code yet. The coordinator that runs the step
table is on an open branch and moves a job from Ready to Building only. The
owner's merge command makes the merge call.

```mermaid
flowchart LR
  sort["To sort"] -.->|decider| ready["Ready"]
  ready -->|a builder starts| building["Building"]
  building -->|branch pushed| review["Review"]
  review -->|SHIP| ci["CI"]
  review -->|fix: round + 1| building
  ci -->|CI result failed| building
  ci -->|guard allows: merge call| merged["Merged"]
  review -->|fix in round 3| owner{{"Waits for the owner"}}
```

**The shape the review recommends** (section 14). This picture has its own
legend: none of it is built yet, so every line is dotted. The owner opens
the app on his own PC. The coordinator host is a choice in the registry.
Every worker ends with a wake label. A heartbeat workflow tells the owner
when the coordinator is quiet.

```mermaid
flowchart LR
  owner([Owner])
  local["App page on 127.0.0.1, from Start-SfApp"]
  github[("GitHub")]
  host["Coordinator host, a registry choice: cloud scheduled task, GitHub Actions workflow or Azure Functions app"]
  guard["Guard"]
  workers["Workers: each ends with one wake label"]
  ci["The target's CI: CI result"]
  heartbeat["Heartbeat workflow"]
  owner -.-> local
  local -.->|gh as the owner, fixed REST paths| github
  github -.->|events, wake labels, schedule| host
  host -.->|reads the pause first, retries safe calls| github
  host -.-> guard
  guard -.->|merge at the checked commit| github
  workers -.-> github
  ci -.-> github
  heartbeat -.->|a problem on the control issue when quiet| github
```

**The whole factory** (section 3b). This picture is the picture of the
README, with its own legend. It replaces the README pictures "How a job
moves" and "The three loops" (SF-README-ONE-PICTURE-1). Three rings of one
size meet in the middle: the inner loop, the outer loop and the memory loop.
Each ring lists its own steps, and the numbers 1 to 11 give the order of a
job. The seam and the merge are where the inner and outer rings meet. The
rule files are where all three rings meet. A solid ring is built and not
proven yet. A dashed ring is not built yet.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/readme/factory-loops-dark.svg">
  <img alt="The Software Factory and its three loops, in one picture. The owner is above the loops. You decide three things in plain words, and you never review code: what done means for a job, yes or no to each proposed rule, and answers to judgement questions. None of the three is built yet. Three rings meet in the middle. Each ring lists its own steps. The numbers give the order of a job. The inner loop takes one job from intake to a pass. 1, Intake by the decider, from your backlog items: not built yet. 2, Job queue: built and not proven yet. Its priority, difficulty and path are not built yet. 3, Build, 4, Check and 5, Fix: built and not proven yet. Check reads what done means: built and not proven yet. The proof that the new test fails first is not built yet: no workflow runs the two test runs. The seam is where the inner ring and the outer ring meet. 6, Reviewers, with the gaming check: built and not proven yet. The weak test check is not built yet. 7, CI result and 8, Guard: built and not proven yet. 9, Merge: built and not proven yet. You run the command. The outer loop brings feedback after a merge. It is not built yet. 10, Feedback sources: CI result on main, GitHub issues and release checks. 11, The decider sorts it: the job opens again, a new item, already known, or not sure. Then a new item goes back to step 1, and a job that opens again goes back to step 2. The memory loop turns mistakes into rules. It is not built yet. A fix verdict, a guard refusal or a job that opens again shows a mistake. A memory note records the mistake. The factory proposes a rule. You say yes or no. The rule goes into the rule files. A check holds each rule. The rule files are where all three rings meet, and every worker reads them. A solid ring is built and not proven yet. A dashed ring is not built yet." src="images/readme/factory-loops-light.svg" width="880">
</picture>

## 1. What it is

The Software Factory works the backlog of a repository with AI workers. Each
backlog item becomes a job. A builder builds it to a branch, reviewers check it,
CI runs, and the factory merges it when every gate passes. The owner is not a
programmer: he watches and acts from one app, and decides only what is his to
decide (scope, spend, releases, Azure, the layer-2 security scan). He reads
no code. His judgement goes into what "done" means, into the rules, and into
the answers to judgement questions (section 3b, The owner's role).

The factory works on any repository on GitHub, new or existing, and with the
tools its owner has. It names no target. What is special to a target is in
that target's settings file (section 9), in the target's own repository. The
bootstrap (section 13) puts the factory into a repository. The first real
target is the owner's choice at cut-over (section 10).

## 2. Design rules

1. **The app is only the user interface.** It reads state, shows it, and writes
   the owner's actions to GitHub. Nothing that moves a job runs in it. The
   factory runs the same with the app closed.
2. **The goal: by default, the owner's PC runs only the app.** Decided
   2026-12-14 by the owner (section 12; section 7, Where builders run by
   default). By default, no worker of any role runs on the owner's PC: no
   builder, no reviewer and no security reviewer. A worker runs on one of
   three hosts, a choice for each target: a GitHub-hosted runner, a
   builder-only runner pool of the owner (a private target only, never a
   CI runner), or Anthropic's cloud. A private target never depends on
   included GitHub Actions minutes. A PC work type is a fourth choice that
   the owner turns on, after a warning: it runs with the owner's own
   GitHub sign-in and rights. The PC is the owner's computer, with Windows
   or macOS. The decision of 2026-11-30 stays for the owner who turns a PC
   work type on: a work type on the PC is a valid choice ("local coding is
   fine. its a choice"), and its jobs wait while the PC is off. The start
   of every worker is automatic, in every place: the owner presses nothing
   to start one (section 7, How a worker starts).

   **The fact today is not the goal.** Since 2026-12-16 the bootstrap's
   catalogue sets no PC work type on: a new install gets the starter set
   (section 7, The starter set; SF-WORKTYPE-STARTER-SET-1). The Claude
   reviews run in Anthropic's cloud (decided 2026-12-30 by the owner,
   section 12). Their scripts and prompts are built, and no sandbox run
   measured them (SF-CLOUD-REVIEWERS-1). The warning before the owner turns a PC
   builder on is not built (SF-BOOTSTRAP-PLAN-KEY-1). A target that an
   older bootstrap made keeps its PC workers until the owner sets them off.
   Every step that this goal makes lighter (Your actions 14 and 15, the
   readiness line Worker admin rights) applies only when no PC work type of
   any role is on.
3. **The target's own CI runners run only CI.** A GitHub-hosted runner may
   run these, each in its own workflow (decided 2026-11-29 from
   SF-ARCH-REVIEW-1; the owner can reverse it; section 14.5):
   - the coordinator;
   - the heartbeat workflow (SF-COORDINATOR-HEARTBEAT-1);
   - a worker whose work type says it runs on a GitHub-hosted runner, for
     example the Copilot cloud agent (formerly Copilot coding agent; section 7)
     and the Claude Code GitHub Action builder (section 7, Where builders
     run by default);
   - the decider workflow on a public target. On a private target it runs
     on the owner's builder-only pool instead (section 5, The decider's
     identity; SF-DECIDER-SOURCE-1).

   A builder never runs on a runner that runs the target's CI (the
   owner's decision of 2026-12-14). A builder of a private target may run
   on the owner's builder-only pool of ephemeral single-use self-hosted
   runners, which never runs CI and whose labels no CI workflow names
   (section 7, Where builders run by default, host 2;
   SF-SETTINGS-BUILDER-RUNNER-1).

   The decider writes its answer only from the decider workflow, with its
   own GitHub App's token (section 5, The decider's identity). The old rule
   was: "The CI runners are for CI only. No
   coordinator, decider or worker runs on them." Its reason was that the
   first target used no GitHub-hosted runners. That reason names one
   target, so it does not bind the factory.
4. **State lives on GitHub and in the repository,** never in a session, a memory
   file or the app. A lost session or a closed app costs a restart, not work.
5. **A merge is decided by rules, never by a model.** The guard checks proof for
   the exact commit.
6. **Unknown is its own answer.** A decider that is not sure says so, and the
   item waits for the owner. The app shows "Not known", never a guess.
7. **Every part is proven in the sandbox first** (section 10). A probe that
   fails changes the design before anything is built on it.
8. **Only real terms.** Every name on screen is a real product, GitHub, Azure
   or Claude term. Rejected words: belt, inbox, numbers, GitHub cloud,
   Delivery Desk.
9. **Swappable parts.** Work types and the decider are entries in the registry,
   and the target's CI runners are entries in the settings file. Adding or
   removing one does not change the rest.
10. **Any project, any tools.** The factory goes into a new or an existing
   repository by its bootstrap (section 13). Every role (the coordinator, the
   decider, the builders, the reviewers, the release security scan) is a
   choice in the registry, with more than one tool
   (section 3a). A work type whose product is missing is off, and the routing
   rules skip it. Version 1 proves the Claude choices first; section 3a marks
   each other choice "to prove". Nothing in the factory names a target or a
   target's product; every target fact is a setting with a default.

## 3. The parts

| Part | What it is | Where it runs |
|---|---|---|
| Backlog item files | The spec and the record, one file per item (`docs/backlog` in the target) | The target repository |
| Job tickets | One GitHub issue per job; labels hold the state; one status comment | GitHub, the target repository |
| Factory coordinator | Moves each job one step by a fixed table, starts workers, merges | A choice in the registry: a Claude Code cloud scheduled task (formerly a routine), a GitHub Actions workflow in the target (to prove), or an Azure Functions app (sections 3a, 5 and 14.5). The first end-to-end run uses the GitHub Actions workflow (decided 2026-12-16 by the owner, section 14.5). |
| Guard | Tested code that refuses any move without its proof | With the coordinator |
| Decider | Answers the judgement questions (section 6) | The decider workflow, a GitHub Actions workflow of the target, with the decider GitHub App's token (section 5, The decider's identity). The model in it is a choice (section 3a). |
| Workers | Builders and reviewers, by work type (section 7) | Their own places (section 7) |
| CI runners | The runners the target's CI uses, named in its settings file | GitHub-hosted, or the target's own |
| Software Factory app | The control panel (section 11): a page that `Start-SfApp` serves on 127.0.0.1, and a Claude artifact as a second home (section 14.6) | The owner's PC |

Section 3b says which loop each part belongs to. The outer loop and the
memory loop add steps to the coordinator and the decider. They add no new
host.

## 3a. Roles and the tools that can fill them

Each role except the app and the layer-2 scan has more than one tool. The
registry (section 7) is the one place that says which tool fills each role
for a target (decided 2026-11-29, SF-ROLE-CHOICE-1). The bootstrap
(section 13) sets each choice to off when the owner does not have its tool.
Every choice is proven in the sandbox (section 10) before a real target uses
it. "To prove" means that no probe has measured that choice yet.
[Which plans you need](plans.md) says which GitHub, Claude and GitHub Copilot
plan each choice needs, one row for each entry of the catalogue
(SF-PLAN-TABLE-1). Each cell there names a documentation page with the date
it was read, or starts with "Not verified". This design is never a source for
a cell: a cell can link it only as a note after "Not verified".

| Role | Choices | What version 1 proves |
|---|---|---|
| Coordinator | Claude Code cloud scheduled tasks; a GitHub Actions workflow in the target, which needs no Azure and no model (section 14.5); the Azure Functions app, which needs no Claude (section 5) | Cloud scheduled tasks, by six probes. The GitHub Actions workflow: built and to prove; probes 1, 2, 3 and 5 passed (SF-ACTIONS-HOST-1), and probe 4 waits for the owner (SF-ACTIONS-HOST-MERGE-1). The first end-to-end run uses it (decided 2026-12-16 by the owner, section 14.5). The Azure Functions app: not built. |
| Decider | Where the answer is written: only the decider workflow, with the decider GitHub App's token (section 5, The decider's identity); an answer from any other place counts for nothing. The model that answers: Claude, through the Claude Code GitHub Action; GitHub Copilot CLI (section 6) | Claude through the Claude Code GitHub Action first: its prompt and the code that writes the answer comment are built (SF-DECIDER-PROMPT-1), and so is the workflow (SF-DECIDER-WORKFLOW-1). It is to prove: no run is measured (SF-DECIDER-SANDBOX-1). Copilot CLI in the decider workflow: to prove, in the decider probes. |
| Builders | The builder work types of section 7. The goal is that a builder never runs on the PC by default: its host is a GitHub-hosted runner, a builder-only runner pool of the owner (never a CI runner), or Anthropic's cloud (section 7, Where builders run by default). | As section 7 says for each. The default Claude builder for every target is the Claude cloud builder in Anthropic's cloud (SF-CLOUD-BUILDER-1). The Claude Code GitHub Action builder is a second choice, and it is not built (SF-ACTION-BUILDER-1). |
| Reviewer | The Claude reviewer, in Anthropic's cloud or on the PC; Copilot code review, which reads only a pull request (section 5); a Copilot CLI reviewer | The Claude cloud reviewer first (decided 2026-12-30 by the owner, section 12): it is in the starter set (section 7). It is built and to prove: no sandbox run measured it (SF-CLOUD-REVIEWERS-1). Copilot code review and the Copilot CLI reviewer: to prove, in the review bake-off. |
| Security reviewer (risky paths) | The Claude security reviewer, in Anthropic's cloud or on the PC; a Copilot CLI reviewer with the security-review skill | The Claude cloud security reviewer (decided 2026-12-30 by the owner, section 12): it is in the starter set (section 7). It is built and to prove: no sandbox run measured it (SF-CLOUD-REVIEWERS-1). The Copilot CLI security reviewer: to prove, in the review bake-off. |
| Layer-2 scan (the owner's branch scan) | Claude Security | Only this choice. |
| Release security scan | Claude Security; the target's own code scanning (a setting) | Claude Security. Code scanning as the only scan: to prove. |
| App | A page that `Start-SfApp` serves on 127.0.0.1, which needs no Claude (section 14.6); a Claude artifact (section 11) | The Claude artifact first, because it is built. The local page: decided 2026-11-29; its first slice (the jobs and the pause) is built and measured on Windows (SF-APP-LOCAL-1). The factory runs the same without the app (design rule 1). |

An owner with only GitHub Copilot has these limits in version 1:

- The coordinator is a GitHub Actions workflow in the target, which is
  built, to prove (section 14.5), and needs no Azure. The bootstrap writes
  it, with the module copy it runs, and `-Tools copilot` accepts it
  (SF-ACTIONS-BOOTSTRAP-1, SF-TOOLS-COPILOT-1). The Azure Functions app is
  not built. The registry marks it `not-built`, and no owner can accept it
  (section 14.7, SF-INSTALL-NOVICE-1).
- The builder is the Copilot cloud agent. It does not start yet for this
  owner. The coordinator of this owner writes the start label with
  `GITHUB_TOKEN`, and a label from `GITHUB_TOKEN` starts no workflow run
  (section 7, How the Copilot cloud agent starts). So no job of this owner
  gets a builder until SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1 is done.
- The token of that start lives only in the GitHub Actions environment
  `factory-copilot-start`, which allows only the default branch. A private
  target on GitHub Free has no environment secrets, so there the Copilot
  cloud agent cannot start with no PC (section 7, How the Copilot cloud
  agent starts). The readiness line Copilot start says so.
- The decider is Copilot CLI after its probe passes. Until then, every item
  at intake waits for the owner.
- The reviewers are Copilot code review and the Copilot CLI reviewer, after
  the review bake-off passes for them.
- The release security scan is the target's own code scanning, which is to
  prove as the only scan.
- The starter set has no Copilot choice (section 7, The starter set). So
  the bootstrap stops and names the builder, the reviewer and the release
  security scan. The owner accepts one choice for each with
  `-AcceptUnproven` (SF-TOOLS-COPILOT-2, SF-WORKTYPE-STARTER-SET-COPILOT-1).
- No security reviewer and no layer-2 scan is proven without Claude. So a
  job on a risky path waits for the owner, and a job that needs a layer-2
  scan waits for the owner.
- The Claude artifact needs Claude. The page of `Start-SfApp` needs no Claude
  (section 11, The local server). It shows the jobs and sets the pause.
  For the other owner actions, this owner works from GitHub until
  SF-APP-ANY-1 is done.

### New Claude features and the roles (SF-CLAUDE-NEW-FEATURES-1)

The owner asked on 2026-12-03 whether `/ship`, `/code-review` and Claude
Approvals can fill parts of the Claude path. This section gives a decision
for each one.

Every fact here comes from Claude's documentation, read 2026-12-04. The
pages are under https://code.claude.com/docs/en/, and each page name is in
brackets. No sandbox run measured any of these features. PR Steward and
Claude Approvals are in public beta, and ultrareview is a research preview
(`claude-ship`, `ultrareview`). So each fact is true only as of that date.

Claude has two groups of features with names that are almost the same:

- **Commands in a Claude Code session:** `/ship`, `/steward`, `/code-review`
  and `/security-review`. They run as the person who types them.
- **Claude Ship:** three agents that an organization turns on for a
  repository. They are Code Review, PR Steward and Claude Approvals. They
  need a Team or Enterprise plan, and they act through the Claude GitHub
  App (`claude-ship`).

| Feature (pages) | What it does | How it starts | Plan and cost | Where it runs | What it writes on GitHub |
|---|---|---|---|---|---|
| `/ship` and `/steward` (`ship-command`, `ship-command-troubleshooting`) | `/ship` commits, pushes and opens a pull request. It reviews the change with `/code-review`. Then it watches the pull request for up to seven days, and pushes fixes for failed checks, merge conflicts and review comments. `/steward` starts only the watch. | Only a line that a person types in a terminal session. "It doesn't start from `claude -p` or from a program." No watch starts on native Windows, in a background session or in `bypassPermissions` mode. | The plan is not stated. The work counts against the usage of the person's session. | The person's own Claude Code session, in a local clone. A watch ends when the session ends. | Commits, the pull request, one summary comment and replies to review comments, all with the person's own `gh` and `git` sign-ins. Claude Code blocks merge, approve, auto-merge and force-push commands while Claude acts without a message. |
| `/code-review` (`code-review-local`, `commands`) | It reviews a diff, a branch, a pull request, a path or a commit range for bugs. Its effort levels are `low`, `medium`, `high`, `xhigh` and `max`. | A typed line. Claude can also start it. A non-interactive `claude -p` run waits for the review and gives the findings in its answer. | Any plan. It counts toward the plan's usage or API billing. | The Claude Code session that starts it. | Nothing, unless a flag asks. `--comment` posts the findings as inline comments on the pull request. The account that posts is not stated. `--fix` changes files in the working tree. |
| `/code-review ultra`, also named ultrareview (`ultrareview`) | "A fleet of reviewer agents in a cloud sandbox" reviews a branch or a pull request. Each finding is reproduced before it is reported. A review takes 5 to 15 minutes. | A typed line: "Claude doesn't start an ultrareview on its own". The `claude ultrareview` subcommand starts one from a script or a CI job, waits, and prints the findings. `--json` prints them as data. | A claude.ai sign-in; an API key alone is not enough. Pro, Max and Ultra get three free runs, one time for each account. After that, usage credits pay: "typically $5 to $25" for each review. Team and Enterprise get no free run, and usage credits must be on for the organization (read again 2026-12-24). | A cloud session on Anthropic's infrastructure. | Nothing, unless `--post` asks. Then one plain comment from the person's own GitHub account, which "isn't a review or an approval". |
| Code Review of Claude Ship (`code-review`, `code-review-pull-requests`, `code-review-costs`) | Several agents review each pull request, and a second step checks each finding. The review levels are Quick, Standard and Deep. It reads `REVIEW.md` "from the base or default branch". | By the repository's setting: one time when a pull request opens, after every push, or manual. A person with write access can comment `@claude review`, and "comments from bots don't start reviews". An automatic review skips a draft and a fork. | A Team or Enterprise plan. Usage credits pay by tokens, and the organization pays. There is no fixed price. An Owner sets a spend limit for each month. | Anthropic's infrastructure. It does not build or run the code. | Inline comments, a summary, and a check run named `Claude Code Review` that ends neutral. The last line of the check run's text holds the count of findings for each severity, as data. "By itself, a review doesn't approve or block the pull request." |
| PR Steward of Claude Ship (`pr-steward`, `pr-steward-setup`, `pr-steward-security`) | It pushes commits to a pull request to fix failed checks, merge conflicts and review feedback. | By the repository's setting: when a pull request opens, or when a person with write access comments `@claude steward` or adds the label `claude-pr-steward-watching`. It skips a pull request that a bot opened. | A Team or Enterprise plan. Usage credits pay by tokens. It has no spend limit until an Owner sets one. | A Claude Code cloud session. | Commits, replies and its label, as the Claude GitHub App. Anthropic's service refuses its approvals. A merge, auto-merge and a force-push are "left to GitHub's branch rules". |
| Claude Approvals of Claude Ship (`approvals`, `approvals-setup`, `approvals-policy`, `approvals-classifiers`, `approvals-github-rules`) | A check reports who must still approve a pull request. It follows a policy file, `.claude/approvals.yml`, on the default branch. A rule can read facts of the pull request and the answer of a classifier. A classifier is a model that answers one question. Claude gives `claude/code_review` and `claude/diff`. A custom classifier is a folder `.claude/classifiers/<name>/` with a `def.yml` file. | By itself, after the policy file is on the default branch: when a pull request opens, at a push, or at the comment `@claude approvals rerun`. | A Team or Enterprise plan, on github.com. Usage credits pay by tokens for each classifier run and each Code Review that a policy starts. Observe mode is billed too. | Anthropic's infrastructure. A custom classifier runs as a Claude Code cloud session. | A check named `Claude Approvals` and a comment. Where a rule says `claude: approves`, also an approving review from `claude[bot]`. It makes no merge: "your branch rules decide what merges". |

**The decisions** (2026-12-04; each "to prove" stays off until its sandbox
probe passes):

- **`/ship` and `/steward` do not fit a role.** There are three reasons.
  1. Only a typed line starts them. The owner decided that the owner presses
     nothing to start a worker (section 12, 2026-11-30).
  2. The watch lives in one session and ends with it. The factory keeps its
     state on GitHub, never in a session (CLAUDE.md hard rule 3).
  3. They act with the owner's sign-in, which is the builder's identity
     (section 5, One identity for each role). So their review is not a
     verdict that the guard can trust.
- **`/code-review` fits the reviewer role, on the PC. To prove.** A start
  script can run it with `claude -p`, so nobody presses anything. It gives
  findings, not the record line that the guard reads. So the work type's
  script must write the record for the exact commit, by a fixed rule. Its
  instructions are built into Claude Code and follow `CLAUDE.md` only. The
  review bake-off (section 10) measures it against the Claude reviewer
  (SF-REVIEW-COMMANDS-ENTRY-1, SF-REVIEW-COMMANDS-PROBE-1).
- **Ultrareview fits the reviewer role, in Anthropic's cloud, as a paid
  choice. To prove, and off.** The `claude ultrareview` subcommand lets a
  script start it and read the findings as data. It needs a machine with a
  claude.ai sign-in to start it, so the PC starts it. Each review costs
  usage credits after three free runs, so the owner sets its limit first
  (CLAUDE.md hard rule 7). Its `--post` comment comes from the owner's
  account, so that comment is not a verdict. The shape of the `--json`
  output is not documented (SF-ULTRAREVIEW-ENTRY-1, SF-ULTRAREVIEW-PROBE-1).
- **Code Review of Claude Ship fits the reviewer role, in Anthropic's cloud.
  It can feed the review proof. To prove.** It starts with nothing pressed
  and with no PC. It is a reviewer that reads only a pull request
  (section 5). Its check run is on the head
  commit, and Claude's page gives a fixed rule to read it from a script. The
  guard does not read this check run today. Four things are not verified,
  and the probe measures each:
  1. whether a review starts for a pull request that the factory opens,
     because an automatic review skips a draft and no bot comment starts
     one;
  2. whether a builder can write a check run with the same name through the
     same Claude GitHub App. The Claude Code GitHub Action uses that App
     when a workflow gives it no other token (`github-actions`);
  3. what the check run says when the spend limit stops a review;
  4. what one review costs.

  It needs a Team or Enterprise plan, so it is not a choice for every owner
  (SF-CLAUDE-CODE-REVIEW-ENTRY-1, SF-CLAUDE-CODE-REVIEW-PROBE-1). Whether it
  can also be the security reviewer is not verified; the same probe compares
  it with the Claude security reviewer.
- **PR Steward does not fit a role.** It is a worker that the coordinator
  does not start and cannot see. The coordinator never starts a worker that
  already runs for the job (CLAUDE.md hard rule 3), and PR Steward would be
  a second one on the same branch. Claude's page says of its merge commands:
  "a command that's written another way can pass both" checks
  (`pr-steward-security`). So only GitHub's branch rules stop a merge by PR
  Steward. A target that the factory works keeps PR Steward off.
- **Claude Approvals fills no role and feeds no proof.** The guard decides
  every merge by tested rules on proof for the exact commit (CLAUDE.md hard
  rule 12). The `Claude Approvals` check is not one of those proofs, and it
  never becomes one. A classifier is a model, and "a pull request's text can
  steer" its answer (`approvals-github-rules`). A builder writes that text.
  "A condition can't read CI results" (`approvals`).

**Claude Approvals and the guard.** The factory's merge call goes through
the guard, and the guard reads its own proofs. No policy file changes what
the guard reads.

- **It can stand beside the guard only as one more refusal.** When GitHub's
  branch rules require the `Claude Approvals` check, GitHub can refuse a
  merge call that the guard allowed. GitHub cannot allow a merge call that
  the guard refused, because the factory does not make that call.
- **It can weaken the factory in three ways, and the factory refuses each.**
  1. A rule with `claude: approves`. Claude's approving review "can meet a
     GitHub branch rule that requires one approval". With GitHub auto-merge
     or a merge queue, "a change can merge without anyone acting"
     (`approvals-github-rules`). That is a merge that the guard did not
     decide.
  2. A reader that takes the check, or Claude's approving review, as a
     proof in place of a review verdict or `CI result`.
  3. A policy file that stops the reviewer. After the file is on the
     default branch, automatic Code Reviews "normally stop" unless a rule
     names `claude/code_review` (`claude-ship`). Then a job has no review
     verdict, and it waits for the owner.
- **The rule for a target that the factory works:**
  - The factory writes no policy file and no classifier.
  - If the owner adds a policy file, every rule says `claude: comments`.
  - GitHub auto-merge and the merge queue stay off for the default branch.
  - If Code Review of Claude Ship is the reviewer, one rule that matches
    every path names `claude/code_review` under `advisory`.
  - `.claude/**` is already in the floor of risky paths (section 5,
    Merging). So a job that changes a policy file or a classifier gets the
    security pass.
- A policy can ask for a person who is not an author. Then every job waits
  for that person. The owner decided that no person reads code at the seam
  (section 12, 2026-12-03), so such a policy is the owner's decision.
- Nothing checks these rules today. The readiness check does not read a
  policy file, auto-merge or the PR Steward label
  (SF-OUTSIDE-MERGE-CHECK-1).

**Other Claude features that were read** (same date):

- **Auto-fix for pull requests** (`claude-code-on-the-web`, `commands`). A
  cloud session watches one pull request and pushes fixes. A person turns
  it on for each pull request, and its replies come from that person's
  GitHub account. It does not fit, for the reasons of `/ship` and PR
  Steward.
- **`/security-review`** (`commands`). It reads the diff of the current
  branch for security defects. Whether a `claude -p` run starts it is not
  stated. It can fit the security reviewer role on the PC. To prove, with
  `/code-review` (SF-REVIEW-COMMANDS-PROBE-1).
- **The Claude Code GitHub Action** (`github-actions`). It runs Claude Code
  in a workflow on a GitHub-hosted runner. With a `prompt` input it runs on
  any GitHub event, with no person. It takes a Claude API key, or a token
  of a Pro, Max, Ultra, Team or Enterprise plan. It can fit the reviewer
  and the security reviewer in a third place, a GitHub-hosted runner. To
  prove. A builder can push a workflow that runs the same Action, so the
  identity rule of section 5 applies (SF-CLAUDE-ACTION-REVIEWER-1). Since
  2026-12-14 it is also a second choice of Claude builder, after the Claude
  cloud builder (section 7, Where builders run by default;
  SF-ACTION-BUILDER-1). Not built.

**The GitHub Copilot match of each feature.** GitHub's pages were read
2026-12-04.

| Claude feature | Decision | GitHub Copilot match |
|---|---|---|
| `/code-review` in a `claude -p` run | reviewer on the PC, to prove | the Copilot CLI reviewer (section 7) |
| Ultrareview | reviewer in the cloud, paid, to prove | Copilot code review at the Max effort level, about $10 for each review (GitHub Copilot code review) |
| Code Review of Claude Ship | reviewer in the cloud, to prove | Copilot code review, which starts by itself when a setting or a ruleset turns that on (GitHub Copilot code review) |
| `/security-review` in a `claude -p` run | security reviewer on the PC, to prove | the Copilot CLI security reviewer (section 7) |
| The Claude Code GitHub Action | reviewer on a GitHub-hosted runner, to prove; the default builder, not built (2026-12-14) | Copilot code review, which runs as a GitHub Actions job (section 7); for the builder, the Copilot cloud agent |
| `/ship`, `/steward`, PR Steward, auto-fix | no role | Agent Merge with "Watch and fix": Copilot fixes failed GitHub Actions workflows and merge conflicts, and makes no merge (Getting pull requests ready to merge with Agent Merge). It fits no role, for the same reasons. |
| Claude Approvals | no role, no proof | none found. GitHub's own branch rules and `CODEOWNERS` are not GitHub Copilot features. |

## 3b. The three loops

Decided 2026-12-03 by the owner (section 12; SF-LOOPS-DESIGN-1). The factory
takes its structure and its terms from one source. It starts at the end
state that the source describes.

**The source.** An engineering post by Anthropic, published 2026-11-25 on
`https://www.anthropic.com/research` and read 2026-12-03. It tells how AI
agents rewrote a production API in another programming language. This
document does not hold the full address of the page, because the factory
words gate refuses one word in it (SF-LOOPS-SOURCE-LINK-1). Each sentence
below that says "the post" is from that page, as read on that date. The post
describes one project. It is not a measurement of this factory, and each new
part below is proven in the sandbox first (design rule 7).

**Why the factory has loops.** The post says that it is easier to check a
result than to make it. It calls this the generator-verifier gap. An agent
writes code faster than anybody can confirm that the code is correct, so the
checks limit the speed. The post gives two measurements from its project:

- An audit found more than 100 test assertions that agents made weaker.
- About 98% of the tests passed, while only about a quarter of real inputs
  gave the correct result.

So a passed test is not proof that a change is correct. The factory needs
checks that a builder cannot make weaker, and feedback from after the merge.

### The terms

Each term is the post's own. Hard rule 9 holds: one thing has one name.

| Term | What it is in the factory |
|---|---|
| Inner loop | A builder works on one job until its verifiers pass (below). |
| Seam | The place between the inner loop and the outer loop, where a change is checked before the merge (below). |
| Outer loop | After the merge, the factory reads feedback about the change and sorts it (below). Not built. |
| Memory loop | A fix verdict, a refusal or a job that opens again becomes a memory note, then a rule, then a check (below). Not built. |
| Verifier | A check that says if a result is correct. The factory's verifiers are: the test run of a builder, the target's CI with its `CI result`, the reviewer, the security reviewer and the layer-2 scan. The guard reads each verifier's result as proof for the exact commit. |
| Worker agent | The post's name for a worker (section 7): a builder, a reviewer or a security reviewer. The factory writes "worker". |
| Coordinating agent | The post's name for one role. In the factory, two parts fill it: the coordinator and the decider. Both keep their names. |
| Fingerprint | The signature that one cause leaves in a check that failed. One fingerprint gets one job (SF-ONE-WORKER-PER-KIND-1). |
| Feedback source | One place that the outer loop reads after a merge. The settings file of the target lists each one. |
| Memory note | One short record of a fix verdict, a refusal or a job that opened again. It is a file in the target repository (design rule 4). |
| Proposed rule | A rule in plain words that an agent writes from a group of memory notes. The owner says yes or no. |
| Judgement question | A question that only the owner can answer. It has plain choices and a recommendation. |

### The inner loop: the builder

In the post, a worker agent has its own cloud sandbox. It guesses a cause,
runs fast checks, and edits until the checks pass. Then it opens a pull
request with the fix and a test. The test fails on the old code and passes
on the new code.

In the factory, the inner loop is the builder (section 7) on the job's own
branch: steps 3, 4 and 6 of "How a job moves". A fix verdict or a failed
`CI result` sends the job back into the inner loop (section 5, the step
table). The builder opens no pull request. It opens after the review (section
14.5, Who opens the job's pull request).

Two parts of the post's inner loop are partly built:

- **What "done" means** (SF-DONE-MEANS-1). At intake, the decider writes two
  or three plain sentences on the job ticket that say what "done" means for
  the job. The builder, the reviewer and the security reviewer check the
  change against these sentences. The owner sees the sentences only when the
  decider is not sure. The sentences are text for the verifiers. They are
  never proof for the guard (design rule 5). Built: the place that holds the
  sentences, the rules for them, the start record that gives them to
  each worker, and the step at intake that stores the decider's answer
  (section 4, What "done" means; SF-DONE-MEANS-INTAKE-1), and the decider
  workflow that gives the answer (SF-DECIDER-WORKFLOW-1; no run is
  measured). Not built: the owner's choice in the app
  (SF-DONE-MEANS-OWNER-1).
- **The test fails before and passes after** (SF-FAIL-BEFORE-PASS-AFTER-1).
  The factory will run the builder's new test on the base commit and on the
  head commit. The guard reads the two results as proof for the exact
  commit. The builder's own word is not proof. Built: the guard's check of
  the test record (below), and the logic of the part that runs the two test
  runs and writes the test record (SF-TEST-RECORD-WRITER-1). Not built: the
  workflow file, its GitHub App and the sandbox run
  (SF-TEST-RECORD-WORKFLOW-1, SF-TEST-RECORD-APP-1,
  SF-TEST-RECORD-SANDBOX-1).

**The test record** (SF-FAIL-BEFORE-PASS-AFTER-1). The proof of the second
part is the test record. When main's settings file has a `testRecord`
section, the guard reads the test record and refuses a merge without it
(section 5, Merging, The test record). With no section, the check is off.
The test record workflow writes the record (section 5, What writes it). It
needs a GitHub App that no install makes yet, so the bootstrap writes no
section, and the check is off on each target (SF-TEST-RECORD-APP-1).

### The seam: the reviewers, CI and the guard

In the post, engineers reviewed each pull request at the seam. They found
one fix that gave the correct output but was not good enough to keep. The
post says that this review by people stayed necessary.

In the factory, the seam is steps 5 and 7 to 10 of "How a job moves": the
reviewer, the security reviewer on a risky path, the target's CI, and the
guard. No person reads code at the seam: that is the owner's decision
(section 12). The guard decides the merge by rules, from proof for the exact
commit (design rule 5). A verdict counts only from a trusted source of the
settings file (section 5, Merging).

Because no person reads code at the seam, the seam needs more proof than it
had. These parts are new:

- the proof that the test fails before and passes after (above);
- **the gaming check** (SF-GAMING-REVIEW-1): the reviewer also says if the
  fix solves the problem that the job ticket states, or only makes the
  checks pass. It writes one fixed line in its report, the gaming answer.
  The guard reads the gaming answer as proof for the exact commit, when
  main's settings file switches the check on (section 5, Merging, The
  gaming answer). Built: the line, the proof, the guard's refusals and the
  question in the bootstrap's reviewer agents. The status comment says when
  the builder and the reviewer are of one model family (section 7, The
  model family of a work type). Not built: the routing of the question to a
  reviewer of another model family (SF-GAMING-ROUTE-1), and the sandbox run
  (SF-GAMING-SANDBOX-1);
- **the tables of what a reviewer read** (SF-REVIEW-READS-ALL-1): a report
  names each changed file, and says if the reviewer read it in full. A report
  that leaves out a file is refused (section 5, What a reviewer read);
- **the weak test check** (SF-WEAK-TEST-CHECK-1): a pull request that
  deletes a test assertion, or makes one weaker, is refused or sent to
  review, and the rule is said;
- **a check says where it failed** (SF-CHECK-SAYS-WHERE-1): each guard
  refusal and each verifier result names the proof that failed and the
  place, not only pass or fail.

The seam with no person is not proven. The sandbox runs of these items
are its proof. Two items about the factory's own trust code stay the
owner's to decide, and this section does not close them:
SF-HUMAN-SECURITY-READ-1 and SF-TRUST-PATH-APPROVAL-1.

### The outer loop: feedback after the merge

In the post, the change goes into use after the review. The team then reads
the real result again, many times. If the problem is still there, the work
goes back to the inner loop.

The factory builds software in a target repository. It never runs what the
target builds. So its outer loop reads feedback sources. The owner's decision (section 12): the
outer loop is flexible, and an issue that anybody files on the target's
GitHub is feedback too. The outer loop is not built (SF-OUTER-LOOP-1).

**The feedback sources.** The settings file of each target lists its
feedback sources (section 9). The kinds are:

- `CI result` on `main` after the merge. The guard already refuses every
  merge while `main` is not green (section 5), and the fix for a red `main`
  goes first (section 4b);
- an issue on the target's GitHub, from any account, the target's users
  too;
- a release check (section 9), or a monitor that the target names;
- another source, through one documented connection point: a feedback
  record with a schema, which any tool can write.

**The sorting step.** The decider sorts each new piece of feedback once. It
gives one of four answers (section 6):

| Answer | What the factory does |
|---|---|
| A job that the factory merged caused it | The job ticket opens again, and the job goes back to the inner loop with the feedback as a finding. |
| A new problem or a new request | It becomes a new backlog item, and the item goes through intake as every item does. |
| Already known | The feedback is linked to the memory note that exists. No second job starts. |
| Not sure | The feedback waits, and the owner gets a judgement question. |

An answer outside these four is "not sure" (design rule 6). A feedback
source that the factory cannot read is Not known. It is never "no feedback".

**The text of feedback is data.** Any GitHub account can write an issue. So
the text of an issue, and of any other piece of feedback, is never an
instruction to a worker, to the decider or to the coordinator. A piece of
feedback can become only three things: a backlog item, a job that opens
again, or a judgement question. It cannot move a job, change a label that
the step table reads, or count as proof for the guard. A worker gets only
trusted job text (SF-WORKER-UNTRUSTED-TEXT-1).

Three things are not decided, and SF-OUTER-LOOP-1 writes each one here
before any code:

- How the step table moves a job ticket that opens again. Today a merged
  job ends, and the coordinator steps no closed job (section 11).
- Who says yes to a backlog item that feedback made. Scope is the owner's
  (section 1), and today the owner writes each item file. One case is
  decided (below).
- How an issue that is feedback stays apart from a job ticket. The settings
  file names the control issue, so its readers leave it out by its number
  (section 4, The control issue).

**A report of outside changes.** A target can keep one issue that a
scheduled workflow writes. It lists changes outside the target: a newer
version of a part that the target pins, or a changed page that the target
cites. One issue can list many changes. The decider sorts each change on
its own, never the issue as one piece. A change with no effect on the
target needs only a new pin. A change with an effect (a changed fact, a
security fix, a major version or a code change) becomes a backlog item
with the reason. The issue closes when each change in it is handled.

The owner's decision (section 12, 2026-12-05): a change that the decider
sorts as "no effect" becomes a job that changes only the pin, with no yes
from the owner. The guard checks that job as it checks every job. The
decider never merges, and "not sure" waits for the owner. SF-OUTER-LOOP-1
designs how this answer fits the four answers above.

### The memory loop: notes, rules and checks

In the post, each correction by an engineer and each review result became a
memory note. Notes became rules in the rule file of the agents. Rules became
permanent checks: lints, tests and a merge check. An agent put the comments
of about 60 reviews into groups and proposed rules. An engineer changed and
approved them. Agents also linked a new record to a known defect, and did
not write a second fix for it.

In the factory, the memory loop is not built (SF-MEMORY-LOOP-1). Its steps:

1. Each fix verdict, each guard refusal that needs the owner and each job
   that opens again gives one memory note. The note is a file in the target
   repository, never in a session or an agent's own memory folder (design
   rule 4).
2. An agent puts the memory notes into groups. For each group it writes a
   proposed rule in plain words.
3. The owner says yes or no to each proposed rule in the app.
4. For each yes, an agent writes the rule and its check: a lint, a test or
   a line in the review rules. That change is a job. It goes through the
   seam as every job does.

A rule never makes the guard weaker. A proposed rule cannot remove a
refusal of the guard, a risky path of the floor (section 5) or a trusted
source. The rule files of a target are on the floor of risky paths, so each
rule change gets the security pass. The reviewers read their rules from
`main` (section 5, Where a reviewer's rules come from), so a rule counts
only after its merge.

### The coordinating agent: the coordinator and the decider

In the post, a script first puts the failures into groups. Then a
coordinating agent gives one worker agent to each new kind of problem. One
cause leaves one fingerprint, so one cause gets one worker.

In the factory, two parts fill this role, and both keep their names:

- The **coordinator** moves each job by the step table and starts the
  workers (section 5). It is rules, not a model.
- The **decider** answers each judgement step from a fixed set of answers,
  or says "not sure" (section 6). It sorts the feedback of the outer loop
  and writes what "done" means.

One cause gets one job (SF-ONE-WORKER-PER-KIND-1, not built): the factory
makes a fingerprint from the check that failed, and a second failure with
the same fingerprint joins the job that exists.

### The owner's role

In the post, the people moved outward with time. First they worked inside
the inner loop. Then they reviewed at the seam. At the end they wrote the
rules and the checks, and their judgement went only into what "correct"
means.

The factory starts at that end state: the owner's decision (section 12). The
owner is not a programmer, so his look at code proves nothing. He does three
things, each in plain words, each in Your actions:

1. **He says what "done" means for a job,** when the decider is not sure
   (SF-DONE-MEANS-OWNER-1).
2. **He says yes or no to each proposed rule** of the memory loop
   (SF-MEMORY-LOOP-1).
3. **He answers each judgement question,** for example "Was this behaviour
   a defect, or did you want it?" Each question has plain choices and a
   recommendation, and GitHub holds the answer (SF-JUDGEMENT-QUESTIONS-1).

The decisions of section 12 and the approvals of section 4a stay his. None
of them asks him to read code.

### What is built

| Part | State | Item |
|---|---|---|
| The inner loop: builder, rounds, a failed `CI result` goes back | in the step table (section 5) | SF-FLOWS-1 proves it end to end |
| What "done" means | the status comment holds the sentences, the step at intake stores the decider's answer in it, and each start record gives them to its worker (section 4); the decider workflow is built, and no run is measured | SF-DONE-MEANS-1, SF-DONE-MEANS-INTAKE-1, SF-DECIDER-SANDBOX-1 |
| The test fails before and passes after | the guard reads the test record and refuses a merge without it, when main's settings file has a `testRecord` section (section 5); the step table asks for the test record run and sends a record that is not `PROVEN` back to the builder; the workflow file and its GitHub App are not built, so the bootstrap writes no section and the check is off | SF-TEST-RECORD-WORKFLOW-1, SF-TEST-RECORD-APP-1, SF-TEST-RECORD-SANDBOX-1 |
| The seam: reviewer, security reviewer, `CI result`, guard | built, with the open items of the board | SF-FLOWS-1 |
| The gaming check | the reviewer writes the gaming answer, and the guard reads it and refuses a merge without `solves the problem` for the head commit, when main's settings file has `gamingCheck` true (section 5); the bootstrap writes no `gamingCheck`, so the check is off until the owner switches it on; the routing to another model family and the sandbox run are not built | SF-GAMING-ROUTE-1, SF-GAMING-SANDBOX-1 |
| The weak test check | not built | SF-WEAK-TEST-CHECK-1 |
| A check says where it failed | the guard names its check and reason; the place is not built | SF-CHECK-SAYS-WHERE-1 |
| The outer loop | not built, except the stop of merges on a red `main` | SF-OUTER-LOOP-1 |
| The memory loop | not built | SF-MEMORY-LOOP-1 |
| One cause, one job | not built | SF-ONE-WORKER-PER-KIND-1 |
| Judgement questions with choices and a recommendation | not built | SF-JUDGEMENT-QUESTIONS-1 |

Three of these items come before the first end-to-end run (section 14.10):
SF-DONE-MEANS-1, SF-FAIL-BEFORE-PASS-AFTER-1 and SF-GAMING-REVIEW-1. All
three are done (2026-12-04). SF-TEST-RECORD-WRITER-1, the second part of
SF-FAIL-BEFORE-PASS-AFTER-1, is done (2026-12-05). Its workflow file, its
GitHub App and its sandbox run are still open (SF-TEST-RECORD-WORKFLOW-1,
SF-TEST-RECORD-APP-1, SF-TEST-RECORD-SANDBOX-1). The other items wait for the scope freeze to end.

## 4. A job ticket

The backlog file stays the spec. The issue carries the state. The pull request
joins them: one merge closes the issue and marks the item DONE.

- When a builder takes an item, its pull request adds one line to the item file:
  `> **Factory** | #<issue> |`.
- The job's branch is `factory/job-<issue>`: one name for each job ticket.
- The coordinator starts a worker with one comment on the job ticket, the
  start record. Its first line is
  `start worker <kind> round <n> commit <commit or none> type <work type>`.
  The lines after it tell the worker the item, the branch, the start commit,
  the start script of the work type and the findings. The worker reads the
  record; the job's details are never in a cloud scheduled task prompt (SF-COORDINATOR-1).
  The start record of a reviewer or a security reviewer also has the line
  `Rules commit: <commit>`: the head commit of the default branch that the
  coordinator read when it started the worker. The worker takes its rules
  from that commit (section 5, Where a reviewer's rules come from).
  With a start commit, it also has `Record line: <record line>`, the last
  line of the worker's record (section 5, Who writes each record).
- A worker ends with one comment on the job ticket, the end record
  (SF-STEP-INPUT-1). Its first line is
  `end worker <kind> round <n> commit <commit or none> result <finished or failed>`.
  The kind, the round and the commit are those of its start record, which
  gives the worker the exact line. A builder writes it after its last push.
  The coordinator reads the state of each worker from these two records
  (section 5, How the coordinator reads a job).
- The issue text names the item file and says that file is the spec.
- The job ticket holds two or three plain sentences that say what "done"
  means for the job (section 3b; SF-DONE-MEANS-1). The status comment holds
  them, in its field `doneMeans`. The rules are below, in What "done" means.
- Labels: `factory:to-sort`, `factory:ready`, `factory:building`,
  `factory:review`, `factory:ci`, `factory:needs-owner`, `factory:merged`,
  `factory:stopped`; `worker:<type>`; `risk:<path>`; `round:<n>`; the three
  job facts `scope:one-job|feature`, `complexity:simple|complex` and
  `risk:risky` (The job facts, below);
  `start:<kind>` for a worker in Anthropic's cloud (section 7, How a worker
  starts), and `start:copilot-cloud-agent` for the Copilot cloud agent. It
  only makes a label event, and no part reads it as state. It comes off when a
  run claimed the worker (section 7, When the start label comes off).
- One more label, `ready-to-merge`: the guard allowed the merge, and the owner
  makes the merge call (The label ready-to-merge, below; SF-READY-TO-MERGE-1).
  It has no `factory:` prefix, because each `factory:` label is a state. No
  part reads it as proof.
- The labels of a finished job. The factory removes each start label from a job
  ticket at Merged or Stopped (the exceptions: section 7). All its other labels stay as the history of the job: the state, the
  round, the work type and the job facts. The app reads them on a closed job
  ticket: the state label says Merged or Stopped in History, and the details
  show each label (section 11). The merge command reads the state label when
  it finishes a merge.
- One status comment, rewritten at each step: state, work type, CI runners,
  rounds, review and security results, CI result, whether the owner is needed,
  the count of runs in a row with a failed read and its times (section
  14.1), what "done" means for the job, the merge command when the owner makes
  the merge call (`ownerMerge`, below), and for a merge the links to the
  review, the CI run and the commit checked.
- The pull request says `Closes #<issue>` and, at merge, sets the item DONE with
  its Done section and release note line.
- No state file is committed (two jobs must never change the same file).
- The issue text names the item file by its path, `docs/backlog/<file>.md`.
  The merge proof reads the item's version from that file (section 8).
  Intake writes it (How intake makes a job ticket, below;
  SF-JOB-TICKET-ITEM-PATH-1).
- The item file says what routing needs (section 7; SF-ROUTE-1), in two lines:
  `> **Paths** | <path>, <path> |` names the files or folders the item
  changes, as plain paths, and
  `> **Needs** | none |` or `> **Needs** | pc-tools, local-suite |` names what
  the job needs beyond a cloud builder (`pc-tools`: a tool that only the PC
  has; `local-suite`: a local suite run). The job facts are labels (below).
- The writer of the item file writes the Paths and Needs lines: the owner,
  or the agent that files the item, and the planner for a child item
  (section 4a). The backlog README that the bootstrap writes, and the user
  guide, show the two lines. The coordinator never writes the item file. It
  reads the Paths line at intake for the risk rules, and both lines at
  routing (SF-ROUTE-INPUTS-1).

**The label ready-to-merge and the field ownerMerge** (SF-READY-TO-MERGE-1,
decided 2026-12-31). A job that the guard allowed waits at CI for the owner's
merge command, with no `factory:needs-owner` label (section 5). Two things say
so:

- **The field `ownerMerge`** of the status comment (schema `job-status`, from
  version 6) is null, or it holds `commit`, `pullRequest` and `command`. The
  step table writes it at CI on an allow of the guard, when the owner makes
  the merge call. Every other status write writes null, also the one of the
  merge command. It counts only while its `commit` is the head commit of the
  job. So after a push it is old, also before the next coordinator run.
- **The label `ready-to-merge`** on the job ticket is for the owner's eye in
  the issue list of GitHub. The coordinator adds it when its step writes
  `ownerMerge`, and `factoryMergesByItself` in the settings file is false. It
  adds it as the last label, and only when no start label is on the job
  ticket (section 7, When the start label comes off).
- The coordinator removes the label when its step gives any other answer: a
  new commit, a refusal of the guard, a wait for the owner, or a move. It
  removes it before the other writes of the step. It also removes it from a
  job ticket that closed (section 7, The event of a closed job ticket). After the merge call, the
  merge command removes it before it adds `factory:merged`.
- A run with a failed read changes no label (section 14.1). A decision of the
  guard on a head that moved at that moment changes none too. The next run
  reads the new commit, and the label goes.
- No merge reads the label or the field. The merge command runs the guard
  again. So a label that somebody sets by hand merges nothing, and the next
  coordinator run removes it.
- A write of this label that fails stops no job. The run says so in its line,
  and the next run tries again. A wait for the owner here would make the
  guard refuse the job.

**How intake makes a job ticket** (SF-INTAKE-1; `Invoke-SfCoordinatorIntake`,
`Private/intake/Intake.ps1`). The coordinator run with no issue does intake
first: the hourly run, a dispatch of the coordinator workflow with the
issue `none`, and on the GitHub Actions host a run for a finished CI run
(`workflow_run`). A run for the control issue does the same when the pause is
off (section 14.2). A run for another issue or a pull request does no intake.

- **A finished CI run does intake.** The coordinator workflow takes the
  issue from `github.event.issue.number`, then
  `github.event.pull_request.number`, then the dispatch input, else `none`.
  A `workflow_run` event gives none of these, so that run has no issue
  (section 14.5). This is intended (decided 2026-12-16 in the review of
  SF-INTAKE-1): with no hourly backstop, a finished CI run on `main` is the
  event that comes after an item file reaches `main`. That run reads the
  issues and the folder each time, and writes only when an item needs a
  job ticket. Not verified: that the `workflow_run` payload has no
  top-level `issue` or `pull_request` (SF-INTAKE-SANDBOX-1). A target
  whose CI does not run on that push waits for another such run
  (SF-INTAKE-TRIGGER-1).

- **What it reads.** The default branch, the folder `docs/backlog` on it,
  and every issue of the target, open and closed, every page. A pull
  request in the issue list is not a job ticket.
- **Which files.** Each `.md` file of the folder except `README.md`. Its
  first line is `# <ITEM-ID>: <sentence>`, and the next line with text is
  its state. Only an item at `**OPEN.**` gets a job ticket. DONE, PARKED
  and DECIDED items get none.
- **Already a job ticket.** An item file gets no job ticket when an issue
  names only its path and that issue is a job ticket (a `factory:` label)
  or a coordinator source wrote it. An issue of another account with no
  `factory:` label is not a job ticket. Intake makes none, and its line
  says Not known, when:
  - a job ticket has the item's ID with another path (a renamed file);
  - two item files have one item ID, also when no issue names either.
    Intake reads each other file whose name starts with that ID (at most
    10 more reads), because only the first line says the ID;
  - a job ticket names the path beside other item paths, and no job ticket
    names only that path. The guard reads no item from such a ticket;
  - an issue with no `factory:` label names the path or has the ID, and
    its author cannot be read (no `user.login`, or no
    `performed_via_github_app` key). Those fields are measured on comments
    only, not on an issue (SF-INTAKE-SANDBOX-1). "Not ours" would let
    intake make a second job ticket.
- **The job ticket.** The title is `<ITEM-ID>: <sentence>`. The text names
  the item file by its path and says that file is the spec. The one label is
  `factory:to-sort`, written in the same call as the issue. No priority
  label: no priority is a default (section 4b). The writer reads its own
  text back with the reader of the merge proof (`Get-SfJobTicketItemPath`),
  so the guard can read the item's version (SF-JOB-TICKET-ITEM-PATH-1).
- **Dropped labels.** GitHub's page for "Create an issue" says: "Only users
  with push access can set labels for new issues. Labels are silently
  dropped otherwise" (https://docs.github.com/en/rest/issues/issues, read
  2026-12-16). When the answer has no `factory:to-sort`, the coordinator
  adds it with its one label writer. A later run adds it to an open issue
  that the coordinator wrote, that names only that item file and has no
  `factory:` label.
- **Limits.** A run reads at most 10 item files that have no job ticket,
  from a start that moves with the hour, as the hourly run steps its jobs.
  Its line says how many it did not read. A DONE, PARKED or DECIDED file
  with no job ticket stays in this count, and each run can read it again
  (SF-INTAKE-CLOSED-READS-1). GitHub lists at most 1,000 files of a folder
  (https://docs.github.com/en/rest/repos/contents, read 2026-12-16), so a
  folder of 1,000 entries or more is Not known, and intake makes nothing.
- **Not known** (hard rule 13). A failed read of the default branch, the
  folder or the issues makes no job ticket. An item file that cannot be
  read, or whose first lines or name the factory does not read, gets none.
  A folder that is not there (GitHub answers HTTP 404) holds no item.
- **Safe to run again** (hard rule 3). The issue write is never retried
  (section 14.1). After an error, the next run reads the issues and finds
  the job ticket that GitHub made, so it makes no second one. A run that
  stops after the issue write and before the label write leaves an issue
  that the next run labels. Only a 4xx answer is a refusal: the line says
  GitHub refused, and the next run tries again. After no answer or a 5xx,
  GitHub can have made the issue: the line says Not known. An error after a
  write still names the write, and the run releases the lock.
- **Two runs at once.** On the GitHub Actions host, the concurrency group
  lets one run go at a time (section 14.5). With the comment lock, a run
  that has a job ticket to make claims the lock under the number of the
  lock issue, which is never a job. It then reads the issues again and
  decides on that read, and reads the lock before each write. A run with
  nothing to write posts no claim.
- **The same run steps it.** A job ticket that intake makes on the GitHub
  Actions host starts no run: a write with `GITHUB_TOKEN` starts no
  workflow (section 14.5). So the run that made it steps it at To sort
  (SF-INTAKE-HOURLY-1). Intake comes first, and then the run reads the open
  issues fresh and steps each job at To sort that does not wait for the
  owner (section 5, the run with no issue). If GitHub does not list the new
  job ticket yet, the next run with no issue steps it.
- **Not built.** A new item file waits for the next run with no
  issue, because no `push` starts the coordinator workflow
  (SF-INTAKE-TRIGGER-1). Not verified: that the issue list shows a new
  issue at once, that `GITHUB_TOKEN` keeps the label of a new issue, who
  wrote an issue as GitHub gives it, and that a `workflow_run` run has no
  issue (SF-INTAKE-SANDBOX-1).

**The job facts** (the owner's decisions of 2026-11-30 and 2026-12-05;
SF-JOB-FACTS-1). Three facts about a job replace the size label. Each fact
has a written rule, and the owner can read and change it.

| Fact | Answers | Label | Who decides |
|---|---|---|---|
| Scope | one job / a feature that needs a design | `scope:one-job` or `scope:feature` | the decider (section 6), from section 4a |
| Risk | normal / risky | `risk:risky` for risky; no risk label for normal | the rules first, then the decider can raise it |
| Complexity | simple / complex | `complexity:simple` or `complexity:complex` | the decider, from the definitions in the settings file |

- **The one writer.** The coordinator writes the three labels at intake (and
  `risk:risky` again from the branch, below),
  for each job ticket, a child item of a feature too (SF-ROUTE-INPUTS-1).
  It applies the risk rules, reads the decider's answers, and writes the
  labels. The decider writes only its answers and its reasons. A person can
  still write a label, and the coordinator never replaces a label that is on
  the job ticket. The intake step, below, gives the rules.
- **The words.** The owner reads "Simple" and "Complex" (the owner's
  decision of 2026-12-05). The label values are the same words.
- **Risk: the rules first.** A job is risky when a Paths entry is on a risky
  path of the settings file or of the floor of risky paths (section 7, When
  a Paths entry is risky). The decider can raise a normal job to risky. It
  can never lower a risky job. So no label says "normal": the coordinator
  writes `risk:risky` when the rules or the decider say risky. Routing
  applies the rules again, so a label never lowers the risk. Any `risk:`
  label makes a job risky, and a risky job gets the security pass.
- **Risk: the branch.** The coordinator also writes `risk:risky` when the
  branch changes a risky path that the item did not name, before the
  reviewers start and again at Review (section 5, The branch risk step;
  SF-ROUTE-RISK-LABEL-1).
- **Complexity: the definitions.** The setting `complexity` of the
  settings file holds the definition of each answer, with a default
  (section 9). The decider reads the definitions. The same setting says
  where a builder of each complexity may run (section 7).
- **Not known.** No scope label, or two, is Not known. For a job with the
  scope one job, no complexity label, or two, is Not known too. A label
  value outside the fixed words is Not known. A job with a fact that is Not
  known waits for the owner. If the decider is not sure of a fact, the
  coordinator writes no label for that fact, and the job waits for the owner
  (hard rule 13).
- A scope or complexity label name compares with no case when routing
  looks for it, so such a label in capitals is never missed. Its value must
  then be one of the fixed words, with its case.
- **A `risk:` label compares with no case** (SF-RISK-LABEL-CASE-1). A label
  is a risk label when its name starts with `risk:`, in capitals or not:
  `Risk:risky` and `RISK:src` make a job risky too. The safe answer is to
  read them, because a risk label can only raise the risk. The text after
  `risk:` is not read. A name that only looks like one, such as `risky:src`
  or `risk-src`, is no risk label. Each part that reads the label uses one
  rule, `Test-SfRiskLabel`: routing, the check of the work type
  label, the intake step, the branch risk step and the step table. The app has the same rule (`isRiskLabel`), and one
  fixture holds both. The rule compares character codes, not the words of
  the PC's language: with the Turkish language settings, the plain PowerShell
  compare does not find `RISK:` (measured 2026-12-24).
- **The name that the coordinator writes is always `risk:risky`.** It writes
  the label only when the job ticket has no risk label in any case, so it
  adds no second one. No part removes a risk label. Whether GitHub reads two
  label names that differ only in case as one label is not verified
  (SF-LABEL-CASE-PROBE-1). If it does, a repository that has `Risk:Risky`
  gives that name back after the write. So the check that GitHub lists the
  written risk label ignores the case of the name.

**The intake step** (SF-ROUTE-INPUTS-1; `Get-SfJobFactsWrite` and the
step table at To sort). The coordinator does it for a job at To sort, in
each run that steps the job:

- **Only a fact with no label.** A scope or complexity label that is on the
  job ticket stays, whoever wrote it. Two labels of one kind, or a value
  outside the fixed words, is Not known: the coordinator writes no label,
  and the job waits for the owner.
- **The decider's answers** are one document in the schema
  `job-facts-answer`, for one job ticket and its item: the three facts,
  the intake answer (The intake answer, below) and the answer for What
  "done" means (below). The coordinator reads them
  for each job at To sort, also when every fact is on a label: only the
  decider gives the intake answer (SF-INTAKE-READY-1). It reads them only
  from a comment of a trusted decider source (section 6, How the coordinator
  reads the decider's answer).
- **The decider runs.** When the coordinator asked the decider less than
  30 minutes ago, and no answer is on the job ticket, the job waits at To
  sort. It does not wait for the owner, and the coordinator writes no
  label. After 30 minutes with no answer, each fact that needs the decider
  is Not known, and the job waits for the owner. Only a run of the
  coordinator after the 30 minutes sees it: an event on the job ticket, or
  the next run with no issue (SF-INTAKE-HOURLY-1).
- **Scope and complexity** come from the decider's answer. A feature gets no
  complexity label and no risk label: its child items get their own facts.
- **Risk.** A `risk:` label on the job ticket stays. Else the rules: a Paths
  entry on a risky path makes the coordinator write `risk:risky`. Else the
  decider's answer: risky writes the label, and normal writes none. If the
  coordinator cannot read the Paths line or the risky paths, the risk is Not
  known, unless the decider says risky.
- **The decider is not sure of the risk, and the rules say normal.** The
  risk is Not known, and the job waits for the owner. No label says normal,
  so the owner accepts a normal risk when an owner ends that wait. The
  coordinator reads it from the issue events, as the question to the decider
  does (section 6). The status comment must show a wait for the owner whose
  reason names this doubt and says that the removal of the label accepts a
  normal risk. An owner must have removed `factory:needs-owner` after that
  status. A reason with a second doubt, about the intake or what "done" means,
  does not say it: that reason tells the owner to set Ready by hand. So if a
  new answer ends the second doubt, the removal still accepts nothing, and the
  job waits again with the reason that says it. So an owner who ended another wait
  (a failed read, a step that stopped) accepted nothing. The removal must also
  come after the comment of the answer that the job has now. The status can
  still show the wait of an older answer, when the run that asked the decider
  again stopped before it wrote the status. So an owner accepts the doubt of
  one answer, never of a later one. A changed title can hide the doubt: a title
  with no item ID has a reason of its own, and the status comment cannot hold
  it (A title with no item ID, below). So the owner may have ended that wait.
  A change of the title is an issue event `renamed` (GitHub's page "Issue event
  types", in the REST API for issue events; its source in the repository
  `github/docs` was read 2026-12-25). Each change counts, whoever made it and
  whatever the titles were. It also counts whenever it was made: the rule
  compares the newest change with the reason that the owner was shown, never
  with a time. The status comment and the answer can both be newer than the
  change, because the coordinator writes the status again after a removal by
  another account, and the decider can answer again. If the title ever changed,
  the owner accepted nothing, unless the reason in the status comment names the
  time of the newest change. The job then waits again, and the reason names that
  time. So the text of the status comment is new and the coordinator writes it.
  The next removal by an owner accepts the risk. The first reason of the doubt
  already names a change from before it, so such a job needs one removal. A run
  that finds the label on does not name the change: the owner can remove that
  label for the title. The same is true of a run that sets the label again
  after another account removed it. So if the first run stopped between the
  label and the status, the owner removes the label one time more
  (SF-RISK-ACCEPT-STOPPED-RUN-1). A `renamed` event with no time that can be
  read is a failed read. Not verified: how late GitHub can list such an event.
  A removal by another
  account does not count: the job waits again, and the reason says so (The
  labels of a job ticket that gate a step, below). The coordinator uses the
  one list of issue events that it read for that rule. If that read fails, it
  is a failed read. So a job with such an answer never goes to Ready in silence, and
  the reason stays the same after a stop (SF-INTAKE-OWNER-REASON-1). A failed
  read of any kind after the owner accepted the risk replaces the reason in
  the status. The owner must then accept the risk one time more
  (SF-RISK-ACCEPT-FAILED-READ-1).
- **Not sure.** No answer, an answer outside the fixed set, a document that
  the schema refuses, or a document for another job ticket or item is "not
  sure" for each fact. For a fact with a not sure answer, the coordinator
  writes no label, and the job waits for the owner. The reason names each
  fact that is Not known. The labels that the coordinator can write go in
  the same label call as `factory:needs-owner`.
- **The owner's answer about a fact.** The owner writes the missing labels
  and removes `factory:needs-owner`. The owner's label stays, whatever the
  decider says. With the intake answer eligible, the next run then moves the
  job to Ready. The risk rules still apply.
- **The intake answer** (SF-INTAKE-READY-1). It is the field `intake` of
  `job-facts-answer`, with one answer of three and a reason. So one question
  still gives one answer, and the trust rules of section 6 hold for it with
  no second reader.
  - `eligible`: a worker can do the whole item as a change of files in the
    target repository.
  - `not-for-the-factory`: the item needs something else. It needs a decision
    of the owner first, or an act by hand outside the repository, or it
    changes no file.
  - `not-sure`: the decider cannot say.
- **To Ready.** The coordinator moves the job from To sort to Ready when the
  trusted answer says eligible, every fact is on the job ticket or not
  needed, the status comment holds a written answer for What "done" means
  (not for a feature), and nothing is left to write. Missing facts come first, in their own
  step. The next step of the same run reads the job fresh and moves it. An
  eligible feature moves too. Routing then makes it wait for the owner
  (section 4a). No other step of the coordinator writes the label Ready.
- **Not for the factory, not sure, or no answer.** The job stays at To sort
  and waits for the owner. The coordinator still writes the facts that it
  knows. The reason names the intake answer and says what the owner can do.
  The coordinator never copies the decider's reason: it points to the answer
  comment.
- **What the owner can do for such a job.** To build it, the owner writes the
  missing labels, changes the state label from To sort to Ready, and removes
  `factory:needs-owner`. That is the owner's own decision, and no decider
  answer is needed for it. To stop it, the owner closes the job ticket: the
  coordinator steps no closed job, and intake makes no second job ticket
  for the item.
- **The owner removes `factory:needs-owner` only.** A trusted answer is still
  there, so the coordinator starts no new decider run. The job waits for the
  owner again with the same reason, which is still true. A removal never says
  eligible. When no trusted answer is there, the removal starts a new series,
  and the coordinator asks the decider one time more (section 6).
- **The item file changes after the answer.** The answer still counts, as
  section 6 says for the facts. To get a new answer, the owner deletes the
  answer comment, and then removes `factory:needs-owner`. The order matters:
  with the answer still there, the coordinator adds the label again. A
  question that is less than 30 minutes old still counts (section 6). So the
  first coordinator run after those 30 minutes asks the new question. On the
  GitHub Actions host, that run needs an event (SF-DECIDER-NO-ANSWER-RUN-1).
  So the owner does this 30 minutes after the question, or later. The same repair is for a job whose answer is not sure because the
  model could not run. The answer counts for the
  item ID of the title: a new title with another item ID makes it an answer
  for another item, which is not sure.
- **The writes of the move.** One label step adds `factory:ready`, then
  removes `factory:to-sort`. Then the status comment. A stop between the two
  label calls leaves both labels. The next run then removes
  `factory:to-sort` (the label repair, section 5). It does the same when the
  job ticket has no status comment yet. A person who adds the label Ready
  beside To sort gets the same result. That gives no new power: the same
  person can change the state label by hand.
- **Safe to run again** (hard rule 3). The step reads the labels fresh and
  adds only the labels that are missing. Adding a label that is on the job
  ticket changes nothing. A run that stops after the label call adds no
  label in the next run.
- **Not built yet.** The reader of the decider's answer (SF-DECIDER-1), the
  question to the decider (SF-DECIDER-FIRE-1; section 6, How the
  coordinator asks the decider), the decider's prompt with the code
  that writes its answer comment (SF-DECIDER-PROMPT-1), and the move to Ready
  (SF-INTAKE-READY-1) are built. So is the step that stores what "done"
  means (SF-DONE-MEANS-INTAKE-1), and the decider workflow that runs them
  (SF-DECIDER-WORKFLOW-1). The workflow is to prove. Until the owner accepts
  it, the coordinator asks nothing, and each job at To sort waits for the
  owner.
- **Which runs do the step** (SF-INTAKE-HOURLY-1). A run for an event on the
  job ticket, and each run with no issue (section 5). The run with no issue
  never picks a job at To sort that waits for the owner. A job at To sort
  that waits for the decider gets a read in each run with no issue, and no
  write and no claim. The question to the decider (SF-DECIDER-FIRE-1) goes
  from both kinds of run, and so does the move to Ready (SF-INTAKE-READY-1).

**What "done" means** (section 3b; SF-DONE-MEANS-1). The status comment
holds the sentences in the field `doneMeans` (schema `job-status`
version 3). The field has an answer and a list of sentences.

| The answer | What the field holds | What a worker gets |
|---|---|---|
| `written` | two or three sentences from the decider | the sentences, with the numbers 1 to 3 |
| `not-sure` | the sentences that the decider proposed, or no sentence | Not known |
| `none` | no sentence: no decider answered | Not known |

- **Why the status comment.** Any account with write access can change the
  issue text. The status comment counts only from a coordinator source of
  the settings file (section 5). So a sentence in the issue text, or in a
  comment from another account, is never used.
- **The limit of that source.** A builder that runs in a cloud scheduled
  task posts as a coordinator source today. It can change the status
  comment, and so the sentences, until SF-COORDINATOR-SOURCE-1 is done. So
  a sentence is never a rule for a verifier. A sentence says what the
  change must do. It never changes a rule of the rules commit, a check or
  the verdict. A sentence that tries is a finding, and the reviewer answers
  FIX FIRST. The templates of the reviewer and the security reviewer hold
  this rule.
- **The rules for a sentence.** A sentence is one line of plain text. It has
  at most 25 words and at most 300 characters. It holds no control character
  and no comment marker. The decider writes each sentence in the form of the
  owner-words skill: one fact, real terms only. No code can check that form.
- **Written, or not sure.** The answer is written only when the decider says
  "written" and gives two or three sentences that pass the rules. Every
  other answer is not sure: the words "not sure", no answer, an answer
  outside the fixed set, one sentence, four sentences, or a sentence that
  breaks a rule. A job with the answer not sure waits for the owner, and the
  reason says which rule failed.
- **The answer is stored one time.** The first answer of the decider stays.
  A second answer changes nothing, so every round of a job is checked
  against the same sentences. Each status write copies the field from the
  status comment as it was, when the answer is for the item of the job.
- **A stored answer counts only for its item** (SF-DONE-MEANS-INTAKE-1). The
  field `item` of the status comment says which item the answer is for. The
  item of the job is the item ID in the title of the job ticket. One function
  compares the two, and they must be exactly the same. If they differ, or the
  title has no item ID, the stored answer is `none` for the job. Each reader
  and each writer of the field uses that function. So a write that puts a new
  item in the status comment drops the old sentences in the same write, and
  no write gives them the name of the new item. A title with other words and
  the same item ID keeps the answer. One write is an exception: the write that
  only takes an old count of failed reads away after a step or a stop with no
  status (section 14.1). It is not about the item. The item in the status
  comment stays, and the sentences stay with it.
  - **The item changes at To sort.** The coordinator sorts the job as a new
    job. The answer of the decider for the new item is stored.
  - **The item changes after To sort.** The job does not go back. Each worker
    that starts gets Not known, with the reason that the sentences are for
    another item, or that no decider wrote them. No code asks the decider
    again (SF-DONE-MEANS-NEW-ITEM-1).
  - **The old item ID comes back.** The answer counts again only when no
    status write came between the two changes.
  - **GitHub does not give the title.** The item of the job is then Not known.
    That is not another item, and not a title with no item ID. A write that
    the coordinator or the merge command makes in that run comes from the old
    status comment. It keeps the old item and its answer as they were. No
    worker starts in that run. The next run that reads the title compares.
- **The item file changes after intake.** The sentences stay as they are.
  A reviewer reads the item file and the sentences. If they do not agree,
  the reviewer writes a finding. No code finds the change
  (SF-DONE-MEANS-ITEM-CHANGE-1).
- **The start record.** The start record of a builder, a reviewer and a
  security reviewer has the line `What "done" means:`. The lines below it
  hold the sentences, with the numbers 1 to 3. When the answer is not
  written, or the coordinator cannot read the status comment, the line is
  `What "done" means: Not known.` and one sentence that says why. A worker
  never reads Not known as a pass: the reviewer checks the change against
  the item file and writes `What "done" means: Not known` in its report.
- **The status comment shows the sentences** in its plain lines, above the
  block, when the answer is written or not sure.
- **The guard never reads the field.** The merge proof has no place for it
  (design rule 5).
- **Old status comments.** A status comment of version 1 or 2 has no such
  field. The reader reads it as the answer `none`.
- **The step at intake** (SF-DONE-MEANS-INTAKE-1). The answer is the field
  `doneMeans` of `job-facts-answer`: `written` or `not-sure`, the sentences,
  and a one-line reason. So one question still gives one answer, one paid
  run gives all of it, and the trust rules of section 6 hold for the
  sentences with no second reader. The coordinator stores the answer in the
  status comment with `Set-SfStatusDoneMeans`, under the lock of the job,
  at To sort.
  - **Before Ready.** The coordinator stores a written answer in the same
    status write as the job facts. A run can stop between the labels and
    that write. The next run then does one more step first: it writes the
    status with the sentences, and the job stays at To sort. The step table
    refuses the move to Ready while the status comment holds no written
    answer.
  - **Not sure.** The job waits for the owner, and no step of the
    coordinator moves it to Ready. The reason names the rule that failed, or
    says that the decider is not sure. It says what the owner can do today:
    write the missing labels, set Ready by hand, and remove
    `factory:needs-owner`. The workers then get Not known, and they check
    the change against the item file. With only `factory:needs-owner`
    removed, the job waits again with a true reason.
  - **When not sure is stored.** Only when the intake answer is eligible and
    the scope is one job. In any other case the job waits already, and a new
    answer can still come. An example is a decider that could not read the
    item file: each of its answers is not sure. A written answer is stored
    in each case, so it is there when the owner sets Ready by hand.
  - **The first answer stays,** also a stored not sure. If the owner deletes
    the answer comment and a new answer comes, the coordinator reads its
    facts. It does not read its sentences. After a stored not sure, the
    reason says that the first answer stays.
  - **Two trusted answers.** They must agree on the word, `written` or
    `not-sure`, as on each fact. Their sentences can differ: two runs of a
    model seldom write the same text. The coordinator then takes the
    sentences of the oldest answer. That is the answer it would have stored
    if it had run between the two.
  - **Not sure, and a risk that the decider is not sure of.** The owner sets
    Ready by hand, and that act settles both. The reason names both doubts
    in each run. The end of the wait does not accept the risk while the
    sentences are not sure, as with an intake answer that is not eligible.
    The reason then does not say that the removal accepts the risk, because
    the removal alone does not help. It also does not name a changed title
    (section 4, The decider is not sure of the risk). When the sentences are
    written, the removal accepts the risk as before. If the status comment shows the
    risk doubt and holds no sentences, the step stores the sentences first
    and replaces that reason. The owner must then accept the risk one time
    more, as after a failed read (SF-RISK-ACCEPT-FAILED-READ-1). The
    coordinator writes the two together, so this needs a second answer or a
    status comment from before this step.
  - **A feature.** It has no builder, so nothing is stored, and the answer
    never stops its move to Ready.
  - **A feature that the owner changes to one job after To sort.** Its status
    comment has the answer `none`, and the decider is not asked again. The
    owner also adds the complexity label, because routing needs it. The
    builder then starts, and its start record says
    `What "done" means: Not known. No decider wrote the sentences.` Each
    worker checks the change against the item file.
  - **A status comment that the coordinator cannot read** (a body that the
    reader refuses, or two status comments). The coordinator stores nothing
    and writes over nothing. The job waits for the owner.
  - **No trusted answer, or a failed read of it.** The coordinator stores
    nothing (hard rule 13).
- **No `@`, no reference, no link** (SF-DONE-MEANS-INTAKE-1). The rules for
  a sentence also refuse these forms:
  - the character `@`;
  - an issue reference: `#` before a digit, `GH-12`, or a path such as
    `/issues/12`, `/pull/12` or `/discussions/12` where the number ends;
  - a link: `://`, `www.` before a name, or the Markdown form `](`;
  - a full commit ID of 40 characters;
  - an HTML character code, such as `&commat;`, which can stand for `@`.

  Some normal sentences hold such a form, and they stay refused: `C#12`, a
  color such as `#0a7d33`, `GET /issues/7`, and code such as
  `handlers[name](value)`. The prompt tells the decider how to write each one.
  A file name such as `docs/pull/2026-notes.md` or `docs/issues/7.md` passes.

  Other forms pass: a short commit ID, a host name with no `www.`, and an
  HTML tag (SF-DONE-MEANS-MARKUP-1). GitHub can make a mention or a
  reference from such text, and then an account gets a notice. The exact
  behaviour of GitHub is not verified here: its documentation was not
  reachable on 2026-12-25. So the factory refuses the text and needs no
  proof of what GitHub does with it. The one rule holds for the status
  comment and for each start record.
- **The answer comment** shows the sentences and the reasons in its json
  block. The factory writes each `@` and each `#` there as its JSON escape,
  as it does with the angle brackets. So the comment holds neither
  character from the decider's text, and a JSON reader gets the same text.
- **The sentences are data.** The decider reads an item file that anybody
  with write access can change. A sentence reaches a builder and a reviewer
  only in the numbered lines of the start record. The limit above holds: a
  sentence never changes a rule, a check or a verdict.
- **Not built.** The owner's choice in the app when the decider is not sure
  (SF-DONE-MEANS-OWNER-1). No sandbox run is done (SF-DECIDER-SANDBOX-1).

**A title with no item ID** (SF-STATUS-NO-ITEM-1; decided 2026-12-24, and
the owner can reverse it). The title of a job ticket starts with
`<ITEM-ID>:`. If GitHub gave the title and it does not start in that form, the
job ticket names no backlog item. The coordinator then starts no worker, asks
no decider and moves the job to no other state. The job waits for the owner.
One write of a state label is the exception: the label repair (section 5)
still removes the old state label of a move that stopped halfway.

- **The reason.** The owner reads "Not known: the job ticket names no backlog
  item." The status document needs an item ID (schema `job-status`), so there
  is no status comment to hold it. The coordinator writes one plain comment on
  the job ticket (`New-SfNoItemComment`). The text is fixed. It holds no text
  from the title or from the job ticket. It also gives the two steps of the
  owner: correct the title, and remove `factory:needs-owner`.
- **Why a comment.** A status document with no item needs a new version of the
  schema, and every reader of the item ID gets a case with no item. A comment
  needs neither.
- **One comment.** The comment holds the line
  `<!-- software-factory:no-item -->`. The coordinator finds it by that line,
  from a coordinator source only. A comment of another account counts for
  nothing. If the comment is there, no run writes a second one.
- **The order.** The comment comes first, and then the label
  `factory:needs-owner`. The run with no issue steps no job that has the
  label. So a run that stops between the two leaves a job that the next run
  still steps, and that run adds only the label. A job that has the label and
  no comment gets the comment at the next run for that job ticket.
- **An answer that is lost.** The run sends the comment one time. If GitHub
  answers with a 4xx status, the comment is refused: the job waits for the
  owner with the label only, and the app still gives the reason. After any
  other failure the run reads the comments again. If the comment is there, the
  run adds the label. If it is not there, the run writes nothing more for the
  job, and a later run reads the comments before it writes.
- **A comment that is not listed yet.** GitHub gives the count of comments with
  the issue. If the count is higher than the list, and the issue changed in
  the last 10 minutes, the run writes nothing. A later run reads again. After
  10 minutes a higher count does not hold the reason back. Not verified: that
  GitHub lists a comment late, and that the count then holds it. If neither
  shows the comment, a second comment is possible (SF-NO-ITEM-SANDBOX-1).
- **After the owner corrects the title** and removes the label, the job goes
  on, and the coordinator writes the status comment. The old comment stays, and
  no part changes it. Its text says that it no longer applies when the title
  starts with an item ID, and that the status comment gives the state. If a
  later title has no item ID again, the same comment applies again, and only
  the label is written.
- **An older reason in the status comment** (review round 1). With no item ID
  the coordinator cannot write the status comment, so it can still show an
  older wait for the owner. The owner can have solved that wait. So the reason
  of the title comes first, in the step table and in the app. The text of the
  comment says that the status comment can show an older reason. When the title
  has an item ID again and the label is still there, the reason of the status
  comment shows again. When the label is gone, the next step writes the
  current reason.
- **Not read is not "no item"** (hard rule 13). A job ticket, or a title, that
  GitHub did not give is a failed read (section 14.1). An empty title that
  GitHub gave names no backlog item: as a failed read it would never reach the
  owner, because no status document can hold its count. The same is true of a
  title that is only a time, which PowerShell reads as a time and not as text.
- **Spaces** before the item ID do not count, in the module and in the app.
- **Another failed read does not hide it.** The title was read, so this comes
  before the count of failed reads. A new status comment for that count needs
  an item ID. One that is there from an earlier title gets one kind of write:
  a run whose reads all work takes an old count and a read wait mark away
  (section 14.1; SF-READ-WAIT-TIME-1).
- **Merged and Stopped.** A job there gets no comment and no label. One case is
  different: the label says Merged and the status comment does not show the
  merge. The merge record needs the item ID, so the owner gets the reason. A
  stop of the job there has the same reason, for the same cause. The
  app gives it when the status comment is not there, or shows another state
  and no wait. The app does not read the proof of the merge, as the
  coordinator does.
- **The app** gives the same reason in Your actions and in the job view. It
  reads the title: the snapshot holds no plain comment. The rule for the title
  is in the module (`Get-SfJobItemId`) and in the app (`itemOfTitle`), and
  `tests/fixtures/job-ticket-titles.json` holds both to the same cases. It
  holds the order of the reasons too (`Get-SfNextStep` and `ownerReasonOf`).

**The control issue** (SF-MERGE-PROOF-2). One issue for each target holds
the owner's switches as labels. Its number is `controlIssue` in the settings
file. It is not a job ticket. It can be the lock issue (section 5), but it
does not have to be: an Azure Functions coordinator has no lock issue.

- `factory:paused`: the owner paused the factory. The guard refuses every
  merge. The coordinator starts no new worker (decided 2026-11-29 from
  SF-ARCH-REVIEW-1; the owner can reverse it; section 14.2).
- `factory:release-stop`: merging stopped between the release security scan
  and the Release press (section 9).

Anybody with write access can set a label, so a label counts only when an
owner set it. The owners are the GitHub accounts in `owners` in the settings
file. The merge proof reads the issue's labels and every page of its issue
events, and gives an answer for each label. The first row that fits gives the
answer. "Later" means after the newest event of an owner, or each event when
no owner made one.

| The label is | The events of the label say | The proof says |
|---|---|---|
| either | a read failed, or `controlIssue` is null | Not known |
| either | an event has a Not known author | Not known |
| on the issue | the newest event is an owner's `labeled` event | true |
| on the issue | anything else, or no event | Not known |
| not on the issue | the newest event of an owner is `labeled` | Not known |
| not on the issue | the newest event of an owner is `unlabeled`, or no owner made one, and each later `unlabeled` event comes directly after a `labeled` event of another account | false |
| not on the issue | the newest event of an owner is `unlabeled`, or no owner made one, and a later `unlabeled` event does not come directly after a `labeled` event of another account | Not known |

`tests/unit/JobLabelRules.Tests.ps1` reads this table. It compares the answer
of each row with the code: the first row for labels or events that were not
read, and the other rows for every sequence of up to 4 events. The case that
`controlIssue` is null has its own test in `tests/unit/MergeProof.Tests.ps1`.

A label name compares with no case: a label an owner writes in capitals
still counts. A login compares with its case, as the trusted sources do. A
Not known pause or release stop makes the guard refuse, and the job waits
for the owner. To clear it, the owner sets the label again and removes it.
This clears each Not known of the table, except the first two rows: a read
that failed, and an event with a Not known author.

**A removal that no event explains** (SF-CONTROL-LABEL-REMOVAL-1). A removal
proves that the label was on. If no event before it shows that, an event is
missing, and nobody can say who set the label. It is not verified that GitHub
can give such a list. Each case, while the label is off:

- **An owner's own removal** is an answer, also with no event before it: the
  owner wanted the label off.
- **A removal by another account** is Not known when no event shows that the
  label was on. This is also so after an older removal: the label cannot be
  removed two times with no event between them. It stays Not known until an
  owner's own event, whatever other accounts do after it.
- **A removal by another account after another account set the label** is
  false. Only an owner's label counts, so there was no pause. This is not the
  rule of the owner wait (below), where the label counts whoever set it.
- **An event with a Not known author** is Not known, also when an owner's own
  removal comes after it. The owner then has no way out by the label. No
  recorded event has such an author (SF-CONTROL-LABEL-AUTHOR-1).
- **An event that GitHub lists late.** If an owner set the label and no
  removal is listed, the answer is Not known. If only another account set it
  and no removal is listed, the answer is false: that label never counted. If
  GitHub lists none of the events yet, nothing shows that one is missing, and
  the answer is false.

An issue whose label was never on has no event of it, so the answer is false.
If an issue has an old removal that no event explains, the owner sets the
label and removes it, one time. Then the answer is false.

A label event counts as the owner's only when its login is in `owners` and
it has no `performed_via_github_app`: the owner made it directly, not
through a GitHub App (SF-OWNER-LABEL-APP-1, decided 2026-11-29). An event
with an owner's login made through a GitHub App counts as another account's.
Why: a Claude Code cloud scheduled task writes with the owner's login and
`performed_via_github_app: claude` (measured on comments, section 5). A
cloud scheduled task, or a model in it, must not lift the pause or the release stop. A
cloud scheduled task can still set a label; the proof then reads it as Not known, which
stops merges. Measured 2026-11-29 in `factory-sandbox` (issues 8 and 17):
every issue event carries the field, null for the owner's own label writes.
An event of the label with no such field is Not known. If the owner's app
later needs to set these labels through a GitHub App, the owner decides
again.

The control issue and the lock issue are never job tickets, whatever labels
they have. The coordinator and the app snapshot leave out the two numbers
that the settings file names (SF-CONTROL-ISSUE-JOBS-1). When the settings
file cannot be read, the coordinator does nothing. The app snapshot then
leaves out no issue, because a real job must not disappear in silence.
Problems says that the two issues are Not known, and that each can show as a
job ticket.

The settings file can name a real job by mistake. The coordinator and the app
then leave that job out. A correct control issue has at most the two labels
above, and a correct lock issue has no label. So an issue that is left out
and has the label of a job state is in the snapshot as `leftOutIssues`.
Problems and the export tool give its number, and name the field of the
settings file to correct.

Measured 2026-11-29 in `factory-sandbox` (issue 8): a label set again while
it was on gave a second `labeled` event with no `unlabeled` event between.
The events of one second came in the order of their ids. The shape of an
`unlabeled` event is not measured yet (SF-MERGE-PROOF-SANDBOX-1).

**The labels of a job ticket that gate a step** (SF-OWNER-LABEL-RULE-1,
decided 2026-12-24). Anybody with write access can set or remove a label of
a job ticket. Three of them decide what the factory does next:
`factory:needs-owner` (the owner wait), `round:<n>` and `worker:<type>`. So
the factory also reads the issue events of the job ticket, and a label counts
only by who made its event. The rule has one parser of events for the pause,
the release stop and these three labels (`Get-SfLabelEventList`). The author
of an event is one of these:

- **An owner.** The login is in `owners` of the settings file (case counts),
  and the event has no GitHub App (`performed_via_github_app` is null). This
  is the rule of the control issue, above.
- **The coordinator.** The login and the GitHub App match a trusted source
  of the kind `coordinator` in `trustedSources` of the settings file. A
  source login that ends in `[bot]` also matches with no GitHub App on the
  event: such a login belongs to a GitHub App. It is not verified which
  value GitHub writes there for a label event of `GITHUB_TOKEN`
  (SF-OWNER-LABEL-SANDBOX-1).
- **Not known.** The event does not have the field
  `performed_via_github_app`.
- **Another account.** Every other author: a worker, a GitHub App that uses
  the login of an owner, and an account that GitHub deleted.

Which events count:

| Label | Who can set it | Who can clear or change it |
|---|---|---|
| `factory:needs-owner` | any account. More waiting is always safe. | only an owner, with an `unlabeled` event of the owner's own |
| `round:<n>` | an owner: any round. The coordinator: the same round, or one round more. The first round it sets is 1, or 2 if no round label was set before. | only an owner can lower the round, or remove the newest round label. The coordinator removes the old round label after it adds the next one. |
| `worker:<type>` | an owner: any type. The coordinator: a type when the job has none (routing), or the same type again. | only an owner can remove or replace the work type |

What the factory does with them, at To sort, Ready, Building, Review and CI.
Merged and Stopped are not checked: the step table moves nothing there.

- **The owner wait.** If an account that is not an owner removes the label,
  the job still waits. The coordinator sets the label again and says so in
  the status comment, before the reason that the comment had. If the comment
  did not show the wait, the step table finds the reason first (section 5, A
  wait whose reason needs the guard). The notice, the
  old reason and the sentence about the model family (section 7) are there
  one time each, however often the label is removed. No other step
  runs. For a title with no item ID there is no status write, and the owner
  reads the reason of the title (A title with no item ID, above). The guard
  refuses the merge in the same case (the field `ownerWait`, since merge proof
  version 7). To go on, an owner removes the label on the GitHub
  page of the job ticket. While the label is off, the newest event of the
  label gives the answer, whatever came before it:
  - no event: nobody set the wait, and the job does not wait;
  - an owner removed it: the job does not wait;
  - a known account that is not an owner removed it: the job waits. This is
    also so when no event shows that the label was on: a removal proves it;
  - an account that is Not known removed it, or the event set the label: Not
    known.
- **The round and the work type.** If a label on the job ticket was not set
  by an account of the table, or another account removed the label that
  counted, the job waits for the owner. To clear it, an owner removes each
  label of that kind on the GitHub page of the job ticket, adds the correct
  one, and then removes `factory:needs-owner`. The status comment gives these
  steps also when the job ticket has two round labels: it keeps the state and
  the round that it showed. An owner's event starts the
  rule again: it clears every earlier change of another account. When an
  owner adds a label of the kind, that also settles each older label of the
  kind that is gone from the job ticket with no event (for example, a label
  that somebody deleted from the repository). It does not settle a label that
  is still on the job ticket, or a change after the owner's event. If the
  owner removes the added label again, it settles nothing. The step
  table reads these two labels. The guard does not: neither is a proof of a
  merge.
- **Not known.** A failed read of the events, an event of the label with no
  id, no time or no label name, or an event with a Not known author is never
  a pass. Labels and events that do not agree are also Not known: a label is
  on the job ticket and no event set it, or it is off and no event removed
  it. Two cases are not a problem: an older round label that counted is off,
  because it decides nothing, and an older label that an owner's event
  settled. The events must also agree with each other: a removal of a round or a
  work type label that no event shows as on is Not known. So is the removal
  of a label that a Not known author set, because that label can be the one
  that counted. GitHub can list an event late (not verified). So each of these is a
  failed read (section 14.1): the job waits for the next run. After 2 hours
  and 3 runs in a row the status comment has the read wait mark, and the app
  shows the job in Problems. The coordinator does not set
  `factory:needs-owner` for it. An owner's own event on the label makes a Not
  known author clear. The guard reads each of them as Not known and refuses.
- **The coordinator's own change of the round.** The coordinator adds the new
  round label first, and then removes the old one. If the events show only the
  removal of the newest round, by the coordinator, then the event of the new
  label is not listed yet. This is Not known, and never a change of another
  account: the next run reads again. It is also Not known when the round that
  the coordinator adds after that does not follow the last one: the event of a
  round between them is not listed. The coordinator never removes a work type
  label, so such a removal does not count.
- **The run's own label writes.** A label that the run itself wrote counts as
  the coordinator's, also when GitHub does not list its event yet. It never
  hides a change that another account made.

The coordinator must keep its identity in `trustedSources`. For each host:

- **A cloud scheduled task** writes comments with the login of the owner
  through the GitHub App `claude` (measured, section 5). The settings file
  has that pair as the coordinator source. A worker in Anthropic's cloud
  writes comments with the same pair (SR-01). It is not verified that a label
  event of either carries the App: a label write from a cloud scheduled task
  is not measured (SF-OWNER-LABEL-SANDBOX-1). There are two cases:
  - **GitHub gives the App.** The worker cannot be told from the coordinator
    for the round and the work type. It cannot clear the owner wait, lower
    the round, or replace a work type. It can raise the round, which costs
    the job a round. It can also set a work type before routing
    (SF-COORDINATOR-SOURCE-1).
  - **GitHub gives null.** The label event looks the same as the owner's own.
    Then a removal by a cloud worker clears the owner wait, and this rule
    does not stop that worker. The same is true for the round, the work type,
    the pause and the release stop.
- **GitHub Actions** writes as `github-actions[bot]`. Each workflow of the
  target that has write access to issues has the same identity
  (SF-ACTIONS-HOST-IDENTITY-1), with the same limits as above.
- **The Azure Functions app** (not built) needs its own GitHub App, and its
  own coordinator source in the settings file.

The shape of an `unlabeled` event is not verified either: no measurement
holds one (SF-OWNER-LABEL-SANDBOX-1). Each answer of the owner to a wait is
such an event. If GitHub leaves out the field `performed_via_github_app`
there, each removal by the owner is Not known. The job then waits again, the
guard refuses it, and the owner cannot make it go on by the label. No merge
opens by this, but each job that waited one time stays stuck. So the sandbox
run comes before the factory works on a real target.

Limits. A worker on the owner's PC writes with the login of the owner and no
GitHub App. GitHub gives nothing that tells it from the owner, so this rule
does not stop it (SF-WORKER-ADMIN-TOKEN-1). The state labels
(`factory:ready` and the others) are still plain labels
(SF-STATE-LABEL-RULE-1).

Old job tickets need no move. GitHub keeps the events, and the rule reads
all of them. A removal from before this rule is judged in the same way: if
another account removed the wait of a job, that job waits for the owner again
one time. The events are judged by the settings file as it is now. If the owner
changes the coordinator source while a job is open, the round and the work
type that the old source set no longer count. That job waits for the owner
one time.

The cost is one more read for each read of a job at these five states, and
one more for each 100 events. There is no such read while the status comment
shows the owner wait and the label is on.

## 4a. Features: a larger item split into parts

Most items are one job for one builder. A feature or a larger improvement is not:
it needs a design first, and then several parts that more than one builder can
build.

**Intake sorts the scope.** The decider adds one more answer: one job / a feature
that needs a design. The answer is the job fact scope (section 4, The job
facts). A feature item becomes a **parent** and does not go to a builder.
Routing reads `scope:feature` and the job waits for the owner, because the
design and the split are not built (SF-FEATURES-1).

**1. Design.** A planner (a Claude worker at high effort, with the target's
architecture document and rules) writes the design into the parent item: what
the target's users see, the contracts and schemas it changes, the change to the
architecture document (an architecture change goes into that document first,
where the target's rules say so), what is out of scope, and how it is proven. The owner approves
the design in the app. Nothing is split before that.

**2. Split.** The planner writes the parts as **child items**, each its own item
file and job ticket, linked to the parent (a `> **Part of** | <PARENT-ID> |`
line in the file; on GitHub the child issues are linked to the parent issue).
Each child says:
- the files it will change, and the children it depends on;
- its three job facts: the scope one job (a child that is a feature is split
  again), its risk and its complexity;
- its tests.

The owner approves the split list once, in the app (Cancel and Escape, like every
dialog).

**3. Build in parallel, merge in order.** The coordinator starts every child whose
dependencies are built and reviewed, on as many builders as the work types allow.
Merging stays in dependency order, and only when the feature's version is the
version being worked on (section 5); until then a finished child waits with its
pull request open and CI green. Ready children of a feature in the version being
worked on go before other ready items (a visible routing rule). Children
that change the same files go one after another. Each child goes through the
normal line: review, security pass where needed, CI, guard, merge.

**4. Each merge leaves main working.** Each child is a whole slice: it builds,
passes every test and breaks nothing for the target's users when it is merged
alone. No on/off switch hides half a feature. So the planner orders the
children so that what the target's users see lands last, after what it needs.

**5. The version is the boundary.** All children of a feature are Must items in
the same version, so a release never ships half a feature: the Release button
stays off until every child is DONE. A feature too large for one version's limits
is split into two features, each whole on its own.

**6. Feature review.** When the last child merges, a reviewer reads the whole
feature against the approved design (the combined change, the target's user
documentation, the architecture document). Its findings become children of the
same parent. Then the parent is DONE.

**What the app shows:** a feature as one row with its children (done / total,
which wait on which), the design and the split as items in Your actions, and the
feature in the version it belongs to.

**Proof in the sandbox:** one feature of 4 children, one depending on another and
two on the same file; the design and split approved in the app; children built on
two work types at once; every merge leaves the sandbox's tests passing; the
release stays blocked until the last child and the feature review are done.

## 4b. Priority: the decider proposes what goes first

Every approved item has a job ticket from intake on. The priority of a job
is one label on that job ticket: `priority:top`, `priority:high`,
`priority:normal` or `priority:low`. A feature's priority applies to all its
parts.

**Who sets the priority** (the owner's direction of 2026-12-03, section 12;
SF-QUEUE-AGENT-1). The owner stands at the end state of section 3b: the
owner decides only when the decider is not sure. This part is not built
(SF-PRIORITY-DECIDER-1). Today only a person writes a priority label.

- At intake, the decider proposes the priority of each job (section 6). Its
  answers are top, high, normal, low or "not sure".
- The decider reads the item file, the version of the item, the items that
  wait for this item, and the owner's rule for each priority. The rule is
  plain text in the settings file of the target, with a default.
- The decider writes the priority label and a one-line reason on the job
  ticket. An example of a reason: "The item fixes a defect in the version in
  work."
- If the decider is sure, the owner gets no question. The app shows the
  priority and the reason on the job.
- If the decider is not sure, it writes no priority label. The job waits for
  the owner. The owner gets a judgement question in Your actions, with the
  four priorities as choices and a recommendation (SF-JUDGEMENT-QUESTIONS-1).
- The owner can change the priority of any job at any time in the app. This
  is not built (SF-APP-ACTIONS-1). Until then, the owner changes the label on
  GitHub.
- The decider proposes only for a job ticket that has no priority label. It
  never replaces a priority label that is on the job ticket, whoever set it.
  So a priority that the owner set stays. A work type label has the same
  rule (section 7).
- No priority is a default. If a job ticket has no priority label, or more
  than one, its priority is Not known, and the job waits for the owner
  (design rule 6). An answer outside the five is "not sure".

Which ready job a builder takes next, in this order:
1. **Fixed first, always:** the fix for a red main, then security Highs.
   Priority cannot move anything above these. This level is a rule that the
   coordinator applies from facts on GitHub. It is never a decider answer,
   and no priority label puts a job into this level or takes one out.
2. **The priority of the job:** Top, then High, then Normal, then Low.
3. **Within one priority:** parts of a feature in the version being worked on;
   then items of the version being worked on and items with no version; then
   items of later versions; oldest first.
4. **A share for later versions:** a setting, default 1 builder slot, kept for
   items of later versions (features first), so a later feature is built and
   reviewed by the day its version starts. A value of 0 keeps no slot.

Priority changes only the order of building. It never lets an item past a gate,
a merge in the wrong version, or a version limit. That is true for a
priority from the decider and for a priority from the owner. So a wrong
priority, or a priority label that another account wrote, can only change
which job a builder takes first. To ship something sooner, the owner moves
it into the version being worked on, and the version limits still apply.
Every change of priority shows in Activity with who made it: the decider
with its reason, or the owner.
## 5. The Factory coordinator

### The step table

| Job is at | When | It does |
|---|---|---|
| each state but Merged and Stopped, also when the state labels cannot be read | the title of the job ticket has no item ID | writes one comment that gives the reason: Waits for the owner. This row comes before every other row (section 4, A title with no item ID; SF-STATUS-NO-ITEM-1) |
| To sort | no trusted answer of the decider is there, the decider workflow is on, and nothing shows that the coordinator asked already | asks the decider: the question record, one start of the decider workflow, then the status; the job stays at To sort and does not wait for the owner (section 6, How the coordinator asks the decider; SF-DECIDER-FIRE-1) |
| To sort | the trusted answer says eligible, every job fact is known, and a label is missing | writes the job fact labels; the job stays at To sort (section 4, The intake step) |
| To sort | the trusted answer says eligible, and every job fact is on the job ticket or not needed | → Ready (section 4, The intake answer; SF-INTAKE-READY-1) |
| To sort | the decider says that the job is not for the factory | Waits for the owner |
| To sort | a fact or the intake answer stays Not known: the decider is off, is not sure, or did not answer in 30 minutes | Waits for the owner |
| Ready | no work type label | routing chooses the work type and writes its `worker:<type>` label; the job stays at Ready (section 7, How the coordinator routes a job; SF-ROUTE-1) |
| Ready | the type of the work type label is only off, or it is not built | starts no builder: the job waits, and not for the owner. It goes on by itself when that changes (section 7, The check of the work type label; SF-ROUTE-PIN-1) |
| Ready | the type of the work type label is not accepted, not in the registry or cannot take the job, or one of these is Not known | starts no builder: Waits for the owner (section 7, The check of the work type label; SF-ROUTE-PIN-1) |
| Ready | a builder of its work type has room | starts the builder → Building |
| Building | a builder is past its time limit with no end record | starts no worker, also after a push: Waits for the owner (A worker past its time limit, below; SF-WORKER-TIME-LIMIT-1) |
| Building | the branch is pushed, the builder has finished, and `CI result` failed on the head | starts a builder again with the failing test, in the same round; no reviewer starts. A builder pushes also when a test still fails (section 7, The test tools of a cloud worker). |
| Building | the branch is pushed, the builder has finished, the job has no `risk:` label, and the branch changes a risky path | writes `risk:risky`; the job stays at Building (The branch risk step, below; SF-ROUTE-RISK-LABEL-1) |
| Building | the branch is pushed and the builder has finished | starts the reviewer, and the security reviewer on a risky path → Review. The reviewers do not wait for a `CI result` (section 14.5, The review does not wait for CI). If a reviewer of the job reads only a pull request, the coordinator first opens the pull request as a draft. |
| Review | the job has no `risk:` label, and the head commit changes a risky path | writes `risk:risky`; the job stays at Review, and the next step starts the security reviewer on the head commit (The branch risk step, below) |
| Review | a reviewer or a security reviewer of the head commit is past its time limit with no verdict | Waits for the owner (A worker past its time limit, below) |
| Review | the verdict is SHIP | takes the open pull request, opens one, or marks the draft ready → CI. On the GitHub Actions host with no pull request: waits 15 minutes for the session of the last reviewer to open it, and then Waits for the owner (section 14.5, Who opens the job's pull request) |
| Review | the verdict is fix | back to the same builder with the findings, round + 1; after round 3 → Waits for the owner |
| CI | `CI result` passed on the head, main merged in | the coordinator builds the merge proof and asks the guard; on its allow, the part that makes the merge call merges → Merged (SF-COORDINATOR-GUARD-1, below) |
| CI | `CI result` failed | back to the builder with the failing test |
| CI | the guard refuses only for reasons that clear, and the test record is missing or on an older commit | asks for the test record run on the head commit, once; the job stays at CI (The test record step, below; SF-TEST-RECORD-WRITER-1) |
| CI | the guard refuses only for reasons that clear, and the test record on the head commit says `PASSES ON BASE`, `FAILS ON HEAD` or `NO TEST` | back to the builder with the test record, round + 1; after round 3 → Waits for the owner |
| CI | no `CI result` on the head, and main is not merged in | the same answer as for a passed `CI result` with main not merged in: Waits for the owner (SF-CONFLICT-NO-CI-1, section 14.3) |
| Ready, Building, Review, CI | a row above would start a builder, a reviewer or a security reviewer, and a script of its work type is missing or Not known | starts no worker and moves no state label: Waits for the owner (The scripts check before a worker start, below; SF-WORKTYPE-SCRIPTS-GATE-1) |

Every step is safe to run again: the coordinator reads the state fresh each
time, and does not start a worker that is already running for a job.

**How a step stays safe to run again** (SF-STEP-TABLE-1,
`Get-SfNextStep`):

- Each step writes its labels first. Then it starts its worker or opens its
  pull request. Then it writes the status comment.
- The merge call goes before the Merged label. The label never says Merged
  for a pull request that is not merged.
- A worker start is keyed by its kind, its round and the commit it starts
  from. If a run stopped after the label write, the next run starts the
  worker. If it stopped after the start, the next run sees the worker and
  waits.
- The pull request is keyed by its head branch (SF-COORDINATOR-2, below:
  How the coordinator opens the pull request). If a run stopped after the
  label write, the next run finds no pull request at CI and opens it. If it
  stopped after the pull request opened, the next run finds it and opens no
  second one. On the GitHub Actions host the coordinator opens none, and the
  command of the last reviewer has the same key (section 14.5).
- The coordinator never starts a builder while any worker runs for the job.
- A run that does not hold the lock does nothing.
- A step that would start a worker waits while the pause is on or Not known
  (section 14.2). A run with a failed read writes the count of failed reads
  first, and nothing else when that write fails (section 14.1).
- A step that would start a worker reads the scripts of its work type
  first, in the same run. A missing script starts no worker (The scripts
  check before a worker start, below).

**The branch risk step** (SF-ROUTE-RISK-LABEL-1; `Get-SfBranchRisk` and
the step table at Building and at Review). The intake writes `risk:risky`
from the item's Paths line (section 4, The intake step). A branch can still
change a risky path that the item did not name. This step finds it before
the guard runs:

- **When.** At Building, when the step table would start the reviewers. At
  Review, in each run that steps the job. A job with a `risk:` label is risky
  already, so only the count of its files matters (Too many files, below).
- **What it reads.** The changed files of the branch at its head commit:
  GitHub's compare of the default branch's head commit with the head commit
  (GET /repos/{owner}/{repo}/compare/{base}...{head},
  https://docs.github.com/en/rest/commits/commits, read 2026-12-16). It is
  the compare that the coordinator reads for "main merged in". Each file
  counts with its path, and a renamed file with its old path too, as the
  guard counts them (`Get-SfChangedPath`).
- **The rule.** `Test-SfRiskyPath` with the settings file of main and the
  floor of risky paths: the guard's one classifier.
- **Risky.** The coordinator writes `risk:risky`, then the status comment.
  The job keeps its state. The next step starts the security reviewer: at
  Building beside the reviewer, at Review on the head commit.
- **Normal.** The step table goes on with its other rows.
- **Not known** (hard rule 13). The job waits for the owner when the
  settings file was not read, the compare has no list of files, the list is
  empty, a file has no name, or the list holds 300 files or more. Under
  "Working with large comparisons", the documentation says that with
  pagination "The list of changed files is only shown on the first page of
  results", and that "it includes up to 300 changed files for the entire
  comparison" (read 2026-12-16). The coordinator does not ask for pages.
  That the same cap holds for a call without pagination is not verified.
  The compare gives no count of files, so a list of 300 files can be cut
  short, and it is never read as complete. An empty list is more likely a
  failed read than a branch with no change, as for the guard. A read that
  GitHub does not answer is a failed read (section 14.1). The job never
  goes to a review without the security reviewer on a list that the
  coordinator could not read. Each reason names the owner's step: add the
  risk label to the job ticket, and the security reviewer reads the branch.
  With any `risk:` label on the job, a list that is Not known stops nothing,
  except a list that is too long.
- **Too many files** (SF-REVIEW-READS-ALL-1). A review of 300 files or more
  gives no record (What a reviewer read, below). So no reviewer starts on such
  a branch, also for a job with a `risk:` label. The job waits for the owner,
  and the reason says: split the item into smaller items. The coordinator
  reads the list for a job with a `risk:` label too. A read that GitHub does
  not answer is then a failed read, as for each other job. A job whose reviews
  are done on the head commit goes on.
- **A job that becomes risky after routing.** Routing reads the place rule
  of a risky job once (section 7, Which builder takes a risky job). The
  work type label stays when this step writes `risk:risky`. So each builder
  start of a job with a `risk:` label reads the place of its work type
  again: the first start at Ready, a start at Building, the start after a
  FIX FIRST, after a failed CI result and after a test record. If that
  place is not `pc` or `anthropic-cloud`, or it is Not known, the job waits
  for the owner, and no builder starts. The reason tells the owner to
  replace the work type label with one of a builder at an allowed place.
  The reviewers still start: the rule is for a builder. The step table
  does not route the job again: a work type label is never replaced by the
  coordinator, whoever set it (section 7), and a second builder at another
  place would take over a branch in the middle of a round. A wait is the
  simplest rule that is safe.
- **A push after the review.** A verdict counts only on its commit. A push
  at Review gives a new head commit, so the step reads the files again
  before any verdict on it counts. A push at CI leaves the head commit with
  no review, and the job waits for the owner (the CI row). The guard reads
  the changed files of the pull request again at the merge, so old evidence
  never merges.
- **Safe to run again** (hard rule 3). Adding a label that is on the job
  ticket changes nothing. A run that stops after the label call reads the
  label in the next run and starts the security reviewer. A label that the
  run wrote must be in each later read of the job in that run, as with the
  work type label. Two runs at once: only the run that holds the lock steps
  the job.
- **Never lower.** The step only adds the label. A later commit that
  removes the risky file leaves the label, as at intake.
- **Not built.** A branch with 300 changed files or more always waits for
  the owner, also when it is not risky (SF-BRANCH-RISK-LARGE-1).

**The scripts check before a worker start** (SF-WORKTYPE-SCRIPTS-GATE-1;
`Get-SfWorkerScriptAnswer`, `Resolve-SfCoordinatorScriptStep`). A start
record that no worker answers leaves the job at "The builder runs" with no
end. Before this check, the coordinator wrote such a record when the target
had no start script for the work type. The readiness check found the gap
(section 13), but only when the owner ran it. Now the coordinator starts no
worker whose scripts it cannot see:

- **When.** At each worker start of the step table: the first builder at
  Ready, a builder at Building, the reviewers at Building, a reviewer or a
  security reviewer at Review, the builder after a FIX FIRST, after a failed
  `CI result` and after a test record. The check comes last, right before
  the start's actions, so no label moves before it. A pause that is on or
  Not known answers first (section 14.2), and nothing is read.
- **What it reads.** The step table asks for the scripts of each kind it
  would start (the action `ask-scripts`). The coordinator reads them on its
  lock, and runs the step table again with the answers, as it does for the
  guard. The entry is the one that the start uses (`Get-SfStartWorkType`):
  for a builder, the job's own work type; for a reviewer or a security
  reviewer, the first usable entry of that role. The coordinator reads the
  name of the default branch once. Then it reads the start, status and stop
  script of the entry from the default branch, with the file read of
  routing (`Get-SfMergeProofFile`). So a builder start adds 4 GET calls, and
  the start of the reviewer and the security reviewer adds 7. If the status
  comment holds a count of failed reads, the read before the claim makes
  these calls too (section 14.1).
- **The rule.** The rule of the readiness check (section 7, The check
  before a job starts): each path is a `.ps1` file under `.factory/`, and
  each is a file on the default branch. A path outside `.factory/` is never
  read.
- **Missing.** GitHub answers HTTP 404 for a script, or a path is outside
  `.factory/`. The job waits for the owner and keeps its state. No start
  record is written. The reason names the kind of worker, the work type,
  each script and its path, and the owner's step: add each missing script
  to the default branch, or write each path in the registry as a `.ps1`
  file under `.factory/`. The status reason holds 1000 characters, and one
  step starts at most two kinds. So the reason cuts a work type name to 40
  characters and a path to 80, with `...` at the cut. If one kind's reason
  is still longer than 495 characters, it names only the first script with
  a problem and counts the rest (`Get-SfWorkerScriptCut`).
- **Not known** (hard rule 13). The registry has no entry for the kind, or
  an answer is not in the check's shape. The job waits for the owner. A
  read that GitHub does not answer is a failed read (section 14.1): the job
  waits for the next run (a read wait, section 14.1). A failed read is never "the script is missing", and never "present".
- **Safe to run again** (hard rule 3). The answers count only in the run
  that read them, and are never stored. Each run reads the scripts again
  before each start. A run that stops after the label move to Building and
  before the start record reads the scripts again in the next run, and
  writes no start record while a script is missing. A run that stops after
  the needs-owner label and before the status reads the scripts again, so
  the status gets the check's reason. Two runs at once: only the run that
  holds the lock steps the job.
- **The owner's way on.** Add the scripts, then remove "Waits for the
  owner" from the job ticket. The next run reads the scripts again and
  starts the worker.

**A worker past its time limit** (SF-WORKER-TIME-LIMIT-1;
`Get-SfWorkerTimeLimitState` holds the one rule, and `Add-SfWorkerTimeLimit`
puts it on the workers of a job; section 14.3). The owner can reverse each
choice here.

- **The records come first.** The time limit counts only for a worker with
  no end record that counts, and no verdict on its start commit. A worker
  that ended keeps its state, whatever its time.
- **The time** goes from GitHub's own time of the start record
  (`created_at`) to the clock of the run. The run reads its clock after the
  comments. At the limit the worker still has time. After it, the worker
  reads as failed.
- **Not known** (hard rule 13). The start record has no time, a time that
  cannot be read, or a time more than 5 minutes after the clock of the run.
  Or the factory could not read the registry, or the limit in it. The job
  waits for the owner. The worker is never read as running, because that
  wait has no end, and never as failed. The step table reads this at Ready,
  Building, Review and CI. A stopped or a merged job stays as it is. A
  reviewer of an older commit whose time is Not known holds only a worker
  start: it can still run, but it pushes nothing.
- **A work type that is no longer in the registry,** or that no longer has
  the role of the worker (section 7, A work type taken out of the registry).
  The worker gets the default limit of 1440 minutes. So its job can finish,
  and the wait still has an end.
- **A failed read comes first** (section 14.1; SF-READ-WAIT-TIME-1). In a run
  with a failed read, no worker reads as past its limit, and the read alone
  never makes the job wait for the owner. After the reads work again, the
  next step reads the time limit. The time of the worker does not stop during
  a read wait. A job with the read wait mark starts no worker. The command on
  the PC still runs the stop script of a worker past its limit.
- **A builder past its limit can still run and push.** So the job waits for
  the owner, and the coordinator starts no worker for the job in any state.
  This holds also when the branch has a new head commit: a push does not
  show that the builder ended. The rule for a failed builder with an end
  record does not change: after its push, a new builder can start from the
  new head commit.
- **A reviewer past its limit** on the head commit makes the job wait for
  the owner. A reviewer pushes nothing. So it does not hold the reviewer of
  a newer head commit, as before for a failed reviewer.
- **At CI,** a security reviewer past its limit no longer runs. So the
  refusal "no security pass is on record" needs the owner
  (`Get-SfGuardRefusalRows`, below).
- **The wait "A worker runs for this job."** holds the next worker start at
  Building, Review and CI. For a reviewer or a security reviewer it ends at
  the time limit, and the next worker starts. For a builder past its limit
  the job waits for the owner (SF-RUNNING-WORKER-NO-END-1).
- **Which run sees it.** A silent worker makes no event. The hourly run
  steps the job. The GitHub Actions host has no hourly run by default
  (section 14.5), so there the wait ends at the next run for the job or the
  next run with no issue (SF-LATE-WORKER-NO-RUN-1).
- **A failed read comes first** (section 14.1). That run cannot read the job,
  so it does not see the worker. The first run that steps the job and whose
  reads all work sees it. No failed read starts a second worker
  (SF-RUNNING-WORKER-NO-END-1).
- **Late words.** A late end record that counts ends the worker as it says:
  finished or failed. A late verdict on the start commit counts as any
  verdict. A late push alone ends nothing. `factory:needs-owner` stays on
  the job ticket until the owner removes it, as for every wait.
- **The count.** A builder past its limit keeps its place in the limit of
  its work type, because it can still run. The coordinator counts the job
  while it is at Building. The command on the PC counts the worker until
  its stop script answered that the worker is gone (section 7).
- **No second start.** The coordinator writes no start label for a worker
  past its limit. No command starts a worker for such a start record.
- **The owner's way on for a builder.** Make sure that the builder stopped.
  Post its end record on the job ticket: the start record holds the line.
  Then remove "Waits for the owner". With `finished` and a push, the next
  run starts the reviewer. With `failed` and a push, it starts a builder
  from the new head commit. With no push, the job waits for the owner again.
- **The way on for a reviewer or a security reviewer.** Only two things move
  the job: its verdict from a trusted source, or a new head commit, which
  gets a new reviewer. After one of them, the owner removes "Waits for the
  owner". An end record does not move the job, and the label alone does not:
  the job waits again with the same reason. The reason on the job ticket
  says this for each kind of worker.
- **No step starts the same worker again** (SF-FAILED-BUILDER-RESTART-1,
  for each kind of worker).
- **Safe to run again** (hard rule 3). Each run reads the records and the
  clock again, and stores no answer. The reason holds the limit and not the
  time that went by, so a later run writes the same status.

**Rounds.** A review fix adds a round. A test record that is not `PROVEN`
adds a round too. A CI failure keeps the round. A fix in round 3 makes the
job wait for the owner, and round 4 never starts. The builder starts with
every finding on the head commit: each fix verdict, then the failed CI
result, then a test record that is not `PROVEN`.

**Waits for the owner.** `factory:needs-owner` is a flag beside the state
label, not a state. The job keeps its state. While the flag is set, the step
table moves nothing. A status comment that shows the wait is not written
again, so it keeps the reason the owner was asked for. If the comment does
not show the wait, the step table writes it with the reason of the owner
wait, or "The job waits for the owner." when there is none. Only an owner's
own removal of the label ends the wait (section 4, The labels of a job
ticket that gate a step). After a removal by another account, the step table
sets the label again. The same section says when the round label and the work
type label make the job wait.

**A wait whose reason needs the guard** (SF-OWNER-WAIT-REASON-1, decided
2026-12-24; the owner can reverse it). A run at CI can stop between the
needs-owner label and the status write. The next run for the job then finds
the label, and a status comment that does not show the wait:

- The step table asks the guard again, and the coordinator runs the step table
  with the answer. The status comment gets the guard's reason.
- The step writes the status comment only. If the guard allows now, or the
  answer would start a worker or a workflow run, nothing of that happens. The
  label stays until the owner removes it.
- The guard refuses each job with this label ("The job waits for the owner."),
  and each job whose label another account removed (section 4). The step table
  leaves these two refusals out: they are not why the job waits. The guard is
  not changed.
- If another account removed the label before a status comment showed the
  wait, the step table finds the reason in the same way, in the run that sets
  the label again. That run asks the guard first. Then it writes the label,
  and then the status comment: the notice of the removal, and the reason
  after it, one time each. While the label is off, no other step runs. If the
  head commit moved, that run writes nothing, and the next run sets the label
  again. While the guard's head commit differs in every run, the label stays
  off, and the job still moves nowhere (SF-GUARD-STALE-LOOP-1). If the run
  stops between the two writes, the next run writes the reason with no notice
  (SF-STOP-REASON-KILL-1).
- At To sort, after such a removal, the coordinator reads the decider's answer
  as for a job with the label on. So it asks the decider nothing, and the
  reason is never about the removed label itself.
- With the label on, a Not known author of the round or of the work type does
  not stop the search: no label moves on the answer. A failed read of the
  label events is a failed read (below).
- If the guard gives no other reason that needs the owner, the status comment
  says "The job waits for the owner." and does not name the guard. This is
  the case when the owner set the label.
- If the head commit moved, the run writes nothing, and the next run asks
  again. If the coordinator cannot ask the guard, the step stops, and the
  status comment says so.
- `needsOwner` true in the status comment ends the search for the reason, and
  no later run asks the guard for the job. So a run writes it only with an
  answer that no later run corrects. The table below says what each answer
  writes. `needsOwner` false beside the label means: the reason is not found
  yet. The app then says that the job waits for the owner and that the status
  comment gives no reason.
- A failed read (section 14.1) writes the count of failed reads and its own
  reason, and past the limit the read wait mark, as without the label. The
  field `needsOwner` stays false in each of these runs, so a failed read never
  ends the search. The label stays. The first run of the job whose reads all
  work takes the mark away and goes on with the search. The reason also says
  that the job waits for the owner, and it does not say that the job goes on
  by itself. A part that the coordinator cannot read (a document, section
  14.1) is not a failed read: it is a reason of the wait.
- A run writes the status comment only when it changes.

| The step table's answer without the label | What the run writes |
|---|---|
| waits for the owner | its reason, `needsOwner` true |
| ask the guard | nothing; the coordinator asks the guard. If the guard refuses only for this label: "The job waits for the owner.", `needsOwner` true |
| ask for the scripts | nothing; the coordinator reads them. After the guard's answer: "The job waits for the owner.", `needsOwner` true |
| a wait at Ready, Building, Review or CI (CI runs, a worker runs, no room, the pause) | "The job waits for the owner.", `needsOwner` false |
| a wait after a refusal of the guard that a run, a worker or the next read ends | the same, `needsOwner` false: the next run for the job asks the guard again |
| a wait after an allow, or after a refusal only for the pause, a release stop or a later version | the same words, `needsOwner` true: these can last for days, and no run asks the guard all that time |
| a wait at To sort or Stopped | the same words, `needsOwner` true |
| a start, a move, another ask, a merge or its record | the same words, `needsOwner` true: nothing does that step while the label is on, so the answer stays |
| any answer at Merged | nothing: a status at Merged needs its merge record |

- Some waits still lose their reason at this stop (SF-OWNER-WAIT-ALLOW-1): a
  wait after an allow, a missing script of a builder that a test record sends
  the job back to, and a wait whose first new answer is another settled one
  (for example, the guard could not read a check in that one run). After a
  removal by another account, the notice alone is also such an answer: CI
  can run again at that time.

**The guard's answer.** An allow counts only for the head commit, in the same
run. A refusal with a check the guard could not read (notKnown), or with no
head commit, makes the job wait for the owner. A refusal of checks that the
guard read makes the job wait, at CI, only when a later run can clear each of
its reasons with no step from the owner. If one reason needs the owner, the
job waits for the owner (`factory:needs-owner`), with the guard's reason
(SF-SECURITY-PASS-STALL-1).

Before this rule, a job that changed a risky path with no `risk:` label
reached CI, and no security reviewer started for it. The guard refused it
with "no security pass is on record" in every run. The job stood still, and
Your actions did not show it.

**Which refusals clear by themselves** (`Get-SfGuardRefusalRows`,
`Test-SfGuardRefusalNeedsOwner`). The table is data: each row names a check
of the guard, the end of the reason's text when the row is for one reason
only, and its class. A refused reason with no row needs the owner, so a new
refusal of the guard never makes a quiet wait. A test holds every check of
the guard-decision schema to at least one row, and holds every refusal that
the guard tests make to its class.

| Check | Reason | Class | Why |
|---|---|---|---|
| ciResult | a run "did not finish" | clears by itself | The run ends, and the next run asks the guard again. |
| ciResult | any other refusal | needs the owner | The CI workflow, or its runs, do not agree with the `CI result` that the step table read. No builder runs at CI to push a new commit. |
| review | every refusal | needs the owner | No reviewer runs at CI. |
| securityPass | "no security pass is on record", while a security reviewer runs on the head commit | clears by itself | The security reviewer writes its verdict. |
| securityPass | every other refusal, and the same reason with no security reviewer that runs on the head commit | needs the owner | At CI the step table starts no security reviewer. |
| layer2Scan | every refusal | needs the owner | The owner runs the layer-2 scan. |
| mainMergedIn | every refusal | clears by itself | The next run reads that main is not merged in, and the step table's own row for it answers. |
| waitsForOwner | an account that is not an owner removed the owner wait | needs the owner | Only an owner can clear it (section 4, The labels of a job ticket that gate a step). |
| waitsForOwner | every other refusal | clears by itself | The job already has `factory:needs-owner`, and the step table moves nothing while it is set. |
| factoryPaused | every refusal | clears by itself | The owner set the pause, and the guard allows again when the pause ends. |
| mainGreen | a run "did not finish" | clears by itself | The run on `main` ends, and the next run asks the guard again. |
| mainGreen | any other refusal | needs the owner | Nothing in the factory makes `main` green while the guard refuses every merge. |
| version | the item is for a later version than the version in work, compared by numbers | clears by itself | The version in work moves up at the Release press (section 9). |
| version | the item is for an earlier version, or the text names versions that cannot be compared | needs the owner | Nothing moves the version in work back, and nothing rewrites the item's version line. |
| releaseStop | every refusal | clears by itself | Merges start again after the Release press (section 9). |
| testRecord | no record; a `PROVEN` record for another head commit; a `PASSES ON BASE`, `FAILS ON HEAD` or `NO TEST` record | the test record step | The step table asks for the test record run, or sends the job back to the builder (The test record step, below). |
| testRecord | every other refusal | needs the owner | No step of the factory clears a source that is not trusted, or an account that another role can also use. No step clears another base commit, or a verdict outside the four. |
| gaming | every refusal | needs the owner | The guard gives these only when main's settings file has `gamingCheck` true. No reviewer runs at CI, and no step sends the job back to the builder for a gaming answer (SF-GAMING-REVIEW-1). |
| proof, pullRequest, settings | none: each reason of these checks is notKnown | needs the owner | Unknown is its own answer (hard rule 13). |

A row matches a reason by the end of its text (`textEnd`), or by a pattern
of the whole text (`textPattern`, `Find-SfGuardRefusalRow`). A test record
reason names a commit, so its text changes with the commit: its row holds
the commit to the form of a commit id, and any other text to the guard's
exact words.

**The test record step** (SF-TEST-RECORD-WRITER-1). When no reason of a
refusal needs the owner, and one reason is of the class "the test record
step", the step table acts on the test record:

- The coordinator gives the step table the trusted test record of the job
  (`testRecord`, from the merge proof's reader `Get-SfJobRecord`). If the
  record is on the head commit and says `PASSES ON BASE`, `FAILS ON HEAD`
  or `NO TEST`, the job goes back to the builder with the link of the
  record as its finding, round + 1. In round 3 the job waits for the owner,
  and round 4 never starts.
- A record on an older commit never sends the job back: it is old evidence.
  The guard names the verdict of the newest record, also for an older
  commit, so the step table reads the commit of the record itself.
- Else the step table gives the action `ask-test-run` for the head commit.
  The coordinator reads the runs of the test record workflow, and finds
  the run whose name holds the head commit (the workflow's `run-name`). A
  run that is queued or in progress: the job waits. A finished run, with no
  record for the head commit: the step stops, and the job waits for the
  owner. No run: the coordinator sends one dispatch. The dispatch is a POST
  that the boundary never retries (section 14.1).
- A finished run: the coordinator reads the job ticket's comments again,
  because the record can come after its read of the job. A trusted,
  readable record for the head commit ends the step, and the next run reads
  it.
- After the ask, the run does no more steps for the job, as after a worker
  start. While the run is queued or in progress, each coordinator run
  claims the lock for the job and reads the list again. It writes nothing
  more until the record comes.
- **Limits not built yet.** The wait for a queued or running run has no
  time limit (SF-TEST-RECORD-RUN-LIMIT-1). The run list, filtered by event
  and branch, gives "up to 1,000 results"
  (https://docs.github.com/en/rest/actions/workflow-runs, read
  2026-12-05). The list reader throws when it reads fewer items than the
  total. Whether GitHub then caps `total_count` at 1,000 is not verified.
  So past 1,000 runs each ask can stop, or the list can leave out the run
  of the job (SF-TEST-RECORD-RUN-LIST-1).
- A coordinator run that stops after the dispatch finds the run in the
  list in its next run. If GitHub lists a run late, a second run can start.
  Two records for one head commit that do not give one verdict are Not
  known (How the coordinator builds the merge proof, below).
- A pause that is on, or Not known, stops the ask, as it stops a worker
  start (section 14.2).
- A test record that the coordinator cannot read makes the job wait for
  the owner, when the step needs it.

A stop between the needs-owner label and the status write keeps the label,
and a later run for the job asks the guard again and writes the reason (A
wait whose reason needs the guard, above, with its limits).

**The status comment** holds one fenced json block (schema `job-status`)
between `<!-- software-factory:job-status -->` and
`<!-- /software-factory:job-status -->`, under plain lines for the owner.
Nothing after the end marker is read: Claude Code adds a footer to each
comment it posts.

**A reviewer that reads only a pull request** (Copilot code review). This
whole path is to prove, in the review bake-off (section 10, stage 1):

- At Building → Review, the coordinator opens the job's pull request as a
  draft. The reviewer reads the draft. The coordinator on GitHub Actions
  opens no pull request (section 14.5), so that host needs its own decision
  (SF-STEP-DRAFT-PR-1). This reviewer cannot follow the order of section
  14.5: its pull request is there before the review.
- The verdict is the reviewer's own words, mapped by a fixed rule. The
  review-rules skill gives every reviewer one report shape, which starts with
  `Verdict: SHIP` or `Verdict: FIX FIRST`. The rule reads only that line.
- A review with no verdict line, or with any other words, has no verdict.
  The job waits for the owner. The coordinator never reads "no must-fix
  comment" as SHIP.
- The verdict counts only for the head commit the reviewer read. A push after
  it makes the verdict old, and the guard refuses it (Merging, below).
- **The effort level is a choice of the owner** (decided 2026-12-30, section
  12), as the model of a work type is. The choices are GitHub's own levels:
  Lite, Balanced, Max and Adaptive. With Adaptive, Copilot chooses Lite,
  Balanced or Max for each pull request from its complexity and risk. The
  app shows GitHub's estimate of the cost beside each level. The review
  bake-off measures Max and Adaptive. Its result is advice to the owner and
  sets the default. It never removes a level. SF-MODEL-CHOICE-1 builds the
  choice. Until then, the level is the one that is set in GitHub.

### Merging

- A GitHub App made for the factory, installed on the target only, with write
  access to contents and pull requests. If its key is held by the factory, it is
  kept in Key Vault and never leaves it. This App is the merge identity: the
  merge GitHub App (The merge identity, below).
- The guard checks for the exact commit: `CI result` passed; the review said SHIP
  on that commit, with the security pass where needed and the layer-2 scan record
  where needed; main is merged in; nothing waits for the owner; the factory is
  not paused; main itself is green. Where main's settings file has a
  `testRecord` section and the changed paths need a test record, the test
  record says `PROVEN` for that commit and its merge base (The test record,
  below). Where main's settings file has `gamingCheck` true, the review on
  that commit gives the gaming answer `solves the problem` (The gaming
  answer, below).
- The guard reads one document, the merge proof (`schemas/merge-proof.schema.json`),
  which the coordinator writes fresh from GitHub, and the target's settings
  file. A proof the coordinator could not read is null in that document, and
  the guard refuses it as Not known. What is risky comes from the settings
  file and the floor of risky paths (below) through the factory's one
  classifier, for each changed path and the old path of each renamed file. A
  review, security pass or scan record counts
  only from a trusted source of the settings file (its kind, login and GitHub
  App). When the factory merges by itself, it does not count from the login
  of another role (One identity for each role, below).
- **The floor of risky paths** (SF-RISKY-FLOOR-1, SF-RISKY-FLOOR-2). The
  classifier holds a built-in list of paths that always need the security
  pass. The settings file can add paths to it, and nothing can remove a path
  from it. A settings file with both risky lists empty still has the floor.
  The floor is the factory's own files, and the rule and settings files that
  the documentation of an agent tool names. The floor is exactly this list:
  - `.github/**` (the workflows, `.github/copilot-instructions.md`,
    `.github/instructions`, and the Copilot CLI agents and skills);
  - `.factory/**`;
  - `.claude/**` (the Claude Code agent definitions, skills, rules and
    settings);
  - `**/.claude/**` (the Claude Code rules in the `.claude/rules` folder of a
    subfolder);
  - `CLAUDE.md` and `**/CLAUDE.md`;
  - `AGENTS.md` and `**/AGENTS.md`;
  - `CONTRIBUTING.md`;
  - `CLAUDE.local.md` and `**/CLAUDE.local.md` (Claude Code);
  - `GEMINI.md` and `**/GEMINI.md` (Gemini CLI, and GitHub Copilot);
  - `AGENTS.override.md` and `**/AGENTS.override.md` (OpenAI Codex);
  - `AGENTS.local.md`, `**/AGENTS.local.md`, `AGENT.md` and `**/AGENT.md`
    (Devin, formerly Windsurf);
  - `REVIEW.md` and `**/REVIEW.md` (Copilot code review);
  - `.mcp.json` (the MCP servers of a Claude Code project);
  - `.cursor/**` (the Cursor rules and MCP servers);
  - `.agents/**` (the skills of Copilot CLI and Devin);
  - `.codex/**` (the project settings of OpenAI Codex);
  - `.windsurfrules`, `.windsurf/**` and `.devin/**` (the rules, skills, MCP
    servers and hooks of Devin, formerly Windsurf).

  The sources, all read 2026-11-30: Claude Code memory
  (https://code.claude.com/docs/en/memory) and MCP
  (https://code.claude.com/docs/en/mcp); GitHub, Support for different types
  of custom instructions, and Copilot CLI, Adding agent skills; Gemini CLI,
  GEMINI.md files; Cursor, Rules, and Cursor, Model Context Protocol; OpenAI
  Codex, AGENTS.md, and Codex, Config basics; Devin, Local Customizations.
  A rule file that no page names is not on the floor. A file that a rule file
  imports (`@path` in `CLAUDE.md`) is not on the floor either. For those
  files the gap is open. SF-REVIEWER-RULES-CHECKOUT-1 will close it: the
  reviewers will read the rules from the default branch. Which more paths
  could steer an agent, and were not found in a page, is SF-RISKY-FLOOR-3.

  A builder's branch can change the rules that its reviewer obeys. So a
  change to these files gets the security pass, whatever the settings say.
  The floor applies to the security pass only, not to the layer-2 scan: the
  layer-2 scan is the owner's own scan, and its paths are the owner's choice.
  Routing uses the same floor (section 7, How the coordinator routes a job).
  The app shows the floor in Settings, Safety. One
  fixture holds the module and the app to the same list
  (`tests/fixtures/risky-path-floor.json`).
  The rule: the reviewers take the repository's rules from the default
  branch, not from the branch under review (Where a reviewer's rules come
  from, below). Not proven yet. The fixed prompts of the Claude cloud
  reviewers make that checkout (SF-CLOUD-REVIEWERS-1), and no sandbox run
  measured it. No start script makes it for a reviewer on the PC
  (SF-REVIEWER-RULES-CHECKOUT-1). Until a run proves it, the floor and the
  security pass are the only defence.
- The guard counts a `CI result` run only when it is the job named
  `CI result` of a GitHub Actions workflow run of the CI workflow on the
  commit (How the factory reads CI result, below). The CI
  workflow is the one workflow file on main, at `mainHeadCommit`, that has a
  job named `CI result`. A branch that adds a workflow with its own `CI result`
  job does not add a run that counts. A check run named `CI result` from a
  GitHub App is not a job of a workflow run, so the jobs list does not hold
  it. Every workflow run of the CI workflow on the commit must
  also be completed with success: a step can make a check run named
  `CI result` through the Checks API with the workflow's own token. Whether
  the jobs list of a workflow run can show such a check run is not measured
  (SF-CI-CHECKRUN-PROBE-1).
- Each text that ties a run to the commit, the workflow file or its result is
  compared character by character, and case counts, so a file whose name only
  looks like the CI workflow's is another file (SF-CI-RESULT-STEP-1).
- The guard also reads the `CI result` job of the CI workflow as the head
  commit holds it. It refuses the merge when that job does not need every
  other job of the workflow, or when its `if` is not exactly `always()` or
  `${{ always() }}`. A job added to the CI after the bootstrap then cannot
  fail outside `CI result` (SF-CI-RESULT-NEEDS-1). The guard's proof takes the
  name, `needs` and `if` from the tree of the file (How the factory reads a
  workflow for the guard, below), never from its lines: a line inside a value
  can look like a key (SF-CI-RESULT-READ-TREE-1).
- **The `CI result` job is the factory's own** (SF-CI-RESULT-STEP-1). A
  branch can change the job's script to `exit 0`. `CI result` then passes when
  a job it needs fails. So the guard compares the job at the head commit with
  the factory's, and refuses the merge when they differ. The script is
  `Templates/bootstrap/ci-result-step.txt`.
  - **Why this, and not the security pass.** The other option was: the
    security pass is necessary when the CI workflow differs from main. It
    adds nothing. The floor of risky paths holds `.github/**`, and no setting
    can remove it (SF-RISKY-FLOOR-1), so such a branch already needs the
    pass. That pass is the judgement of a model. Hard rule 12 asks for a rule.
  - **The check step** is the first step. It has `shell: pwsh`, one variable
    in `env` with the value `${{ toJSON(needs) }}`, the factory's script as a
    block text (`|`), and a free `name`. It has no other key. So it has no
    `if`, `continue-on-error`, `working-directory`, `background`, `wait` or
    `parallel`. The indent and the line endings of the file do not count.
    `|-` and `|+` pass, because the lines are the same. A folded text (`>`)
    and a text in quotes refuse.
  - **The name of the variable** can be `SF_NEEDS`, or another name in the
    form `^[A-Z][A-Z0-9]*_NEEDS$`, the same in `env` and in the script. The
    workflow recorded from the sandbox has `SB_NEEDS`. The name changes
    nothing in the result, because the value is exact.
  - **A later step** can only have `name`, `run`, `shell` and `env`, and it
    must have `run`. The factory's own CI has one. It cannot hide a failure:
    "A default status check of `success()` is applied unless you include one
    of these functions", and `success` "Returns `true` when all previous steps
    have succeeded" (Expressions, Status check functions). So a step with no
    `if` does not run after the check failed. `continue-on-error` "Prevents a
    job from failing when a step fails" (Workflow syntax): without it, the
    failed check fails the job. A step with `uses` is refused, because an
    action can have a `pre` part, which runs "at the start of a job, before
    the `main:` action begins" (Metadata syntax, `runs.pre`). No step can come
    before the check.
  - **The keys of the job** are on a list: `name`, `needs`, `if`, `runs-on`,
    `permissions`, `timeout-minutes` and `steps`. Any other key refuses:

    | Key | Answer | Why |
    |---|---|---|
    | `runs-on` | only `ubuntu-latest` | On a self-hosted runner, or one that an expression names, the factory does not know what `pwsh` is. |
    | `timeout-minutes` | a whole number, 1 to 999 | GitHub cancels a job that takes too long, and cancelled is not success. |
    | `permissions` | free | The check uses no token, and a later step runs only after the check passed. |
    | `env`, `defaults` | refuse | They reach the check step. |
    | `container`, `services` | refuse | The check then runs in, or beside, an image that the branch chose. |
    | `strategy` | refuse | A matrix can make many jobs, or none. |
    | `outputs`, `concurrency`, `environment`, `uses`, and each other key | refuse | The factory's job has none, and a new key of GitHub is not known to be harmless. |

  - **The keys of the workflow** outside `jobs` are on a list too: `name`,
    `run-name`, `on`, `permissions`, `concurrency`, `cache-mode` and
    `defaults`. `concurrency` can only cancel a run, and a cancelled run does
    not pass the guard. `defaults` can hold only `run` with `shell`: "GitHub
    uses the most specific default setting", and the check step names its own
    shell. A default `working-directory` reaches the check, so it refuses.
  - **`env` at the top of the workflow refuses.** It gives its variables to
    "the steps of all jobs in the workflow" (Workflow syntax, `env`), and the
    factory does not know that each name is harmless for the check. **The
    cost:** many ordinary workflows have it. Such a target gets no merge until
    the owner moves each variable to the jobs that use it. The bootstrap and
    the readiness check say so before the first merge. This is a choice of the
    factory, and the owner can reverse it.
  - **Which job.** The job whose `name` is exactly `CI result`, plain or in
    quotes. Two such jobs are Not known. A name as a block text, over
    more than one line or with an escape in quotes is read as the text that
    YAML gives. The file is Not known when that text differs from `CI result`
    only in its spaces and line breaks. It is also Not known when a block text
    or an escape gives exactly `CI result`, and when a `name` is empty: GitHub's documentation does not say what it shows
    for an empty name (Workflow syntax, `jobs.<job_id>.name`,
    https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax,
    read 2026-12-24 from the page source). A name with an expression
    is another name. GitHub can show such a job as `CI result` too: the guard
    then needs both to pass, because every job with that name in the runs
    counts.
  - **A key two times** makes the file Not known, in every mapping of it. YAML
    asks for unique keys (YAML 1.2.2, section 3.2.1.1), and which one GitHub
    takes is not known. A job id is such a key: a second `ci-result:` block
    can hide the first. At the top of the workflow, in `jobs`, in the job and
    in its steps, two keys that differ only in case count as one key.
  - **A workflow file on main that the factory cannot read** can hold the job,
    so the CI workflow is Not known and the guard refuses each merge. The
    merge proof names each such file (`ciWorkflowsNotRead`), and the guard's
    reason names it too. The bootstrap says it in each state of the CI, and
    the readiness check says Not known. Both give the cause, with the line or
    the job. The guard's reason names three files at most, and counts the
    others and each file name that it does not write. The reason for `CI
    result` on main has the same cause, so it is one short sentence with no
    file names. The agent guide lists
    the forms, and one test holds the list and the reader together. The owner
    merges the correction, because the guard refuses each merge until then.
  - **Not known in the proof.** When the file is there and its text does not
    show one clear `CI result` job, `ciResultJob.found` is null. The guard's
    reason then says how to write the file.
  - **A target with its own `CI result` job**, with its own script, gets no
    merge. The bootstrap never changes that job. The bootstrap, the readiness
    check and the guard's reason name what differs and what to do. The text
    of the job is in the agent guide (`docs/agent-guide.md`, The CI result
    job). The guard's reason names the first differences, and counts the
    others.
  - **One kind of fault at a time.** The guard gives one reason for the job,
    in this order: no such job, a job that it does not need, its `if`,
    `continue-on-error`, then what differs from the factory's job. After the
    owner corrects one, the guard names the next.
  - **A new factory release can change the script.** The guard accepts only
    the script of its own factory version. A target with the older script gets
    a refusal that names the older version as a possible cause, and the same
    fix. The pull request that brings the new script passes this check,
    because the guard reads the job at the head commit.
  - **What the guard does not see.** The jobs that `CI result` needs can have
    tests that prove nothing. Another job of the run can have a token that
    writes to GitHub: whether it can change the result of the `CI result` job
    is not verified (SF-CI-CHECKRUN-PROBE-1). A self-hosted runner can have
    the label `ubuntu-latest`: which runner GitHub then takes is not verified.
    The factory trusts the image of the GitHub-hosted runner.
  - **The sources.** Workflow syntax and Contexts (the pages below),
    Expressions
    (https://docs.github.com/en/actions/reference/workflows-and-actions/expressions)
    and Metadata syntax
    (https://docs.github.com/en/actions/reference/workflows-and-actions/metadata-syntax),
    read 2026-12-24 from the page source in `github/docs` at commit
    `4810584fb4e8cbac9a162cda0bdcad0b35de0dea`. No sandbox run has shown the
    refusal yet (SF-CI-RESULT-STEP-SANDBOX-1).
- **No job of the CI workflow has `continue-on-error`**
  (SF-CI-CONTINUE-ON-ERROR-1). The guard refuses the merge when a job of the
  CI workflow at the head commit has the key on the job or on a step, and
  names the first jobs and counts the others. The `CI result` job counts too. Only the plain word `false`
  passes, and on the `CI result` job even that refuses, because the factory's
  own job does not have the key (above). `true`, an expression, a text in quotes, an alias and an empty
  value each refuse, because only `false` is known to change nothing.
  - **Why, on a step.** The key "Prevents a job from failing when a step
    fails" (Workflow syntax, `jobs.<job_id>.steps[*].continue-on-error`).
    When such a step fails, "the `outcome` is `failure`, but the final
    `conclusion` is `success`" (Contexts, `steps` context). So a test step
    can fail, its job passes, and `CI result` passes.
  - **Why, on a job.** The key "Prevents a workflow run from failing when a
    job fails" (Workflow syntax, `jobs.<job_id>.continue-on-error`). The
    guard needs each run of the CI workflow to pass, and this key makes a run
    pass with a failed job. The pages do not say what `needs.<job_id>.result`
    is for such a job, so what the `CI result` job then reads is not verified
    (SF-CI-CONTINUE-ON-ERROR-SANDBOX-1). The refusal does not depend on it.
  - **What it costs.** A target that has the key on a step that is not a test,
    for example an upload, gets no merge until the owner removes it. The
    guard cannot tell which step is a test. The bootstrap names each such
    job at the install (section 13).
  - **What the guard does not see.** A step in another file is the subject of
    the next bullet. A command that cannot fail (`npm test || true`)
    and a test script that runs no test are not a shape of the workflow at
    all. The security reviewer's agent definition names these checks. It
    reads the change when a changed path is risky; `.github/**` always is.
  - **The sources.** The pages Workflow syntax for GitHub Actions
    (https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)
    and Contexts reference
    (https://docs.github.com/en/actions/reference/workflows-and-actions/contexts),
    read 2026-12-24 from the page source in `github/docs` at commit
    `4810584fb4e8cbac9a162cda0bdcad0b35de0dea`.
- **The files that the CI workflow calls** (SF-CI-CALLED-FILES-1). A job of
  the CI workflow can call a reusable workflow, and a step can use an action.
  The steps are then in another file, and `continue-on-error` there "Prevents
  the action from failing when a step fails" (Metadata syntax,
  `runs.steps[*].continue-on-error`). So the guard follows each call to a file
  of the same repository, at the head commit, and from each file to the next.
  It refuses a merge for `continue-on-error` in such a file by the same rule,
  and names the file and the job or the step. The status comment holds 1000
  characters, so the guard cuts a long name in its middle, names the first
  places and counts the others. The readiness check gives each one in full, but
  only for the default branch: it does not read the head of a pull request.
  - **Which calls it follows.** `$/<path>`, which GitHub resolves to the
    repository "at the running commit". A job can also call a reusable
    workflow with `./<path>`: GitHub documents that it "is from the same
    commit as the caller workflow". The value must be a plain or quoted text.
    An alias and an escape are read as the text that YAML gives. A job can call only a file in `.github/workflows`. An action
    is a folder with `action.yml` or `action.yaml`.
  - **Not known, and so a refusal:** a `uses` with an expression, a `..`, an
    absolute path or another unclear form; a file that is not there, was not
    read or is not in the forms of the reader; a folder with both action
    files, because the documentation does not say which one GitHub takes; and
    a file that calls itself, directly or through others.
  - **The text of an action must be the text that runs**
    (`Read-SfMergeProofActionFile`, `Get-SfActionAttributeProblem`). The factory
    reads the stored text of the file. If GitHub gives the action to the
    runner from a git archive, a `.gitattributes` file in the repository can
    change that text or leave the file out. A comment
    `# $Format:%n      continue-on-error: true$` is then a real
    `continue-on-error: true`. **That GitHub uses an archive for a `$/` action
    is not verified** (SF-CI-CALLED-FILES-SANDBOX-1), and the documentation
    does not say how an action comes to the runner. The guard takes the
    stricter answer.
    - **What git does,** measured 2026-12-25 with a local `git archive` of git
      2.43.0. These change the text or leave the file out: `export-subst` (in
      the folder of the action, in a folder above it, with a pattern in
      quotes, through an `[attr]` macro of the root, and in a line that ends
      in CRLF), `export-ignore` on the file or on a folder (`action.yaml` then
      takes the place of `action.yml`), `ident`, and
      `working-tree-encoding`. These do not: `text`, `text=auto`, `crlf`,
      `binary`, `diff`, `merge`, `linguist-*`, `whitespace` and `-delta`.
      `eol=crlf` and `eol=lf` change line ends only. A `.gitattributes` file
      in a folder below the action does nothing.
    - **Which files count:** the `.gitattributes` file of the root and of each
      folder on the path of the action, at the head commit.
    - **The safe attributes** are a list, with exact names: `text`, `crlf`,
      `eol` (`lf` or `crlf`), `binary`, `diff`, `merge`, `whitespace`,
      `conflict-marker-size`, `delta` and `linguist-*`, also with `-` or `!`.
      `export-subst`, `export-ignore`, `ident` and `filter` are safe only with
      `-` or `!`. Each other attribute counts as one that changes the file.
    - **A line with another attribute** gives Not known, but not when its
      pattern provably cannot match the file or a folder on the path. So
      `*.png filter=lfs`, `/tests export-ignore` and `docs/** export-ignore`
      do not stop a merge. A pattern with a quote, a backslash, `[` or `?`, or
      with `!` at its start, proves nothing. For each other pattern, one of
      two facts is enough. The text after its last `*` or `/` is not the end
      of a name on the path. Or the pattern has a `/` before its end, and the
      path does not start with the text before its first `*`. The compare does
      not see case. `action.yml` and `action.yaml` both count, because
      `export-ignore` on one of them selects the other. A later line that
      takes the attribute away changes nothing in this answer. For many
      such lines the factory only cannot prove that they do not change the
      file, for example `*.[pP][nN][gG] filter=lfs`. The reason says this, and
      it names two patterns that the factory can prove.
    - **An `[attr]` line** with such an attribute gives Not known for each
      action, because a macro can give a safe name a new meaning. Its `[`
      proves nothing, so the rule for patterns holds it.
    - **Not known too:** a folder with the name `.gitattributes`, and a
      `.gitattributes` file that GitHub did not give, that is not UTF-8, or that has a control character other than a tab, CR
      and LF. A byte order mark at its start is left out, and the line after
      it counts.
    - **Links.** The contents interface gives, for a symbolic link to a file
      of the repository, "the content of the file" that it points to (Get
      repository content). So the guard reads each folder on the path as a git
      tree, one folder at a time, which has the mode of each entry (Get a
      tree). Not known: a symbolic link (mode 120000) or a submodule (160000)
      as the action file, as a folder on the path or as `.gitattributes`; a
      tree with `truncated` that is not false; and an entry with no path, mode
      or id. What GitHub runs for such a link is not verified.
    - **The bootstrap plan and the readiness check** use the same rule on what
      the bootstrap read. A Git tree can hold two files whose names differ
      only in capital letters, for example `ci.yml` and `CI.yml`. So the
      tables of texts and of blob ids see case, and each file keeps its own
      text.
    - **The name of a factory file is exact.** When the target has only a file
      whose name, or whose folder, has other capital letters, the bootstrap
      writes no second file beside it, and the plan names the file. This is
      true for each file that the bootstrap writes, but for two. A new CI
      workflow takes a free name. `docs/backlog/README.md` is written only
      when the target has no folder `docs/backlog`. For the settings file and
      the registry the plan stops. For a module copy in a folder with other
      capital letters it stops when the GitHub Actions coordinator is on.
      Without that coordinator it writes no file of the Copilot start. A file
      in the module copy with another name counts as a changed copy.
    - **The readiness check** names such a file for the settings file, the
      registry, the scripts of the work types, the merge workflow, and the two
      files of the GitHub Actions coordinator (its workflow and
      `factory-commit.txt`). The result is then Missing. It does not look at
      the Copilot start workflow or at the agent files.
    - **A called reusable workflow** does not get this check. GitHub
      documents only that it is from the same commit as its caller. That a
      `.gitattributes` file or a link cannot change what GitHub runs there is
      not verified (SF-CI-CALLED-FILES-SANDBOX-1). The same is true for the
      CI workflow itself.
    - **The sources.** The pages Get a tree
      (https://docs.github.com/en/rest/git/trees#get-a-tree) and Get
      repository content
      (https://docs.github.com/en/rest/repos/contents#get-repository-content),
      read 2026-12-25 from the data of the pages in `github/docs` at commit
      `4810584fb4e8cbac9a162cda0bdcad0b35de0dea`. The pages gitattributes
      (https://git-scm.com/docs/gitattributes) and git-archive
      (https://git-scm.com/docs/git-archive), read 2026-12-25 from their
      source in `git/git` at commit
      `b8df996a24bc06948c56486b388fbc1434fcb18b`: attributes "are by default
      taken from the `.gitattributes` files in the tree that is being
      archived".
  - **The limits,** for all called files of one CI workflow together: 20
    files, 10 levels, 200000 characters, 100000 nodes and 30 seconds. Past a
    limit the answer is Not known. The actions can be in 50 folders at most,
    with the root and each folder on a path. All `.gitattributes` files on
    these paths together can have 50000 characters. The coordinator holds its lock while it
    works, and a builder's branch writes the files. After 30
    seconds the guard follows no more calls, starts no read and starts no
    wait. A read that already runs, and the work on one file, can end later.
    The bootstrap holds no lock, so it has no time limit. The limits are the
    factory's choice. GitHub's own limits are 10 levels and 50 workflows
    (Reusing workflow configurations).
  - **The cost.** A CI workflow that calls no file of its repository takes no
    more reads. A called workflow that is also on main takes none, because
    the proof reads that file already. Another called workflow takes one
    read. An action takes one read for its file. Before that, the guard reads
    the commit, each folder on the path of the action with the root, and each
    `.gitattributes` file in these folders. It reads each of these one time
    for all actions of a proof. So an action in `.github/actions/unit`, with
    one `.gitattributes` file in the root, takes 7 reads, and a second action
    beside it takes 2 more. The most for one proof is 121: 20 files, 1 commit,
    50 folders and 50 `.gitattributes` files.
  - **An action with `./` is always Not known.** GitHub reads it from "the
    runner's checked-out workspace", and not from the commit. A step before
    it can put other files there: a checkout, a `run` step, a cache or an
    artifact. The guard reads the commit, so it could read another file than
    the one that runs. The way out is `$/`, which needs no checkout and which
    the documentation recommends. **So a target with a `./` action in its CI
    changes it to `$/` before the factory merges there.** GitHub Enterprise
    Server does not have `$/` (Workflow syntax, read 2026-12-24). Such a target
    there gets no merges, unless it moves the steps of the action into a
    workflow.
  - **This repository by its name is Not known.** This is decided:
    `<owner>/<name>/<path>@<ref>` with the name of the target itself, also with
    `.git` at the end of the name, is never followed. The ref can be another
    commit, which no review saw. The way out is `$/`. An old name of a renamed
    repository is not seen, and counts as another repository.
  - **What the guard does not see.** An action or a workflow of another
    repository, and a Docker image, stay outside the guard: the target trusts
    them by its own choice. An action of another repository can itself have a
    step with `uses: ./<path>`. GitHub resolves that path in the checked-out
    files, so it runs a file of the target, and a pull request can change that
    file. The guard does not read the other repository. So it does not see the
    call, and it does not see `continue-on-error` in that file. The security
    reviewer looks for it, but only in a pull request that needs a security
    pass: such a file alone does not make its path a risky one. The guard also
    does not read the program of an action, and a program can hide a failure.
    It also does not check if a `.gitattributes` file changes such a program. A called workflow can have a job
    that did not run, and what `needs.<job_id>.result` then is, is not
    verified (SF-CI-CALLED-FILES-SANDBOX-1).
  - **Before the first merge.** The bootstrap and the readiness check follow
    the same calls on the default branch and say the same thing. The agent
    guide lists the forms (The files that the CI calls), and one test holds
    the list and the code together.
  - **Not verified:** how `continue-on-error` in a called file reaches
    `needs.<job_id>.result` of the CI workflow
    (SF-CI-CALLED-FILES-SANDBOX-1). The refusal does not depend on it.
  - **The sources.** Workflow syntax (`jobs.<job_id>.uses` and
    `jobs.<job_id>.steps[*].uses`), Metadata syntax and Reusing workflow
    configurations (the pages above and below), read 2026-12-24 from the page
    source in `github/docs` at commit
    `4810584fb4e8cbac9a162cda0bdcad0b35de0dea`.
- **How the factory reads a workflow for the guard**
  (SF-CI-CONTINUE-ON-ERROR-1, `Read-SfWorkflowYaml`). A builder's branch
  writes the workflow, so the reader must not be fooled by its form. A search
  for a word in the lines is not enough: YAML can write one key in quotes, in
  braces on one line, or through an alias. The reader reads the whole file
  into a tree, from its first line, and accepts only the YAML shapes that it
  knows. It never skips a line.
  - It reads mappings, lists, plain and quoted values, block texts (`|` and
    `>`), brackets and braces, comments, and anchors and aliases. GitHub reads
    anchors and aliases (Reusing workflow configurations, YAML anchors and
    aliases,
    https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations,
    read 2026-12-24 from the same source).
  - It does not read, on purpose: a quoted value over more than one line, a
    key with an escape in it, an escape that YAML 1.2.2 does not have, a key
    written with `?`, a tag, a tab outside a block text, an unusual line break, a number after `|` or `>`, an anchor
    name used two times, and a second document. The proof then says null, and
    the guard refuses as Not known. The guard's reason says how to write the
    workflow. The bootstrap names the line or the job.
  - **It ends in a short time.** The coordinator holds its lock while it
    reads. A file with more than 200000 characters, or with a line of more
    than 20000, is Not known. So is a tree that is more than 40 levels deep,
    and a file whose aliases stand for more than 100000 nodes, for all its
    jobs together. A chain of aliases is not a level of the tree, so the walk
    does not call itself for each alias. These limits are the factory's
    choice. A target with a larger workflow gets no merge.
  - **The words are exact.** `-ceq` in PowerShell does not see some
    characters, for example U+200B: it says that `false` with U+200B in it is
    `false`. So the reader compares each word that lets a job pass with
    `-cmatch` and `\z`. The fields of a run are compared exactly too (above).
    The other comparisons of the proof and the guard, for example those of a
    review record, do not do this yet (SF-ORDINAL-COMPARE-2).
  - The key counts at any depth in a job, so a step in a `parallel` group
    counts. It does not count where GitHub lets the workflow's writer choose
    the names (the page Workflow syntax, above): under `env`, `with`,
    `secrets`, `outputs` and `strategy` of a job, under `env` and `with` of a
    step, under `env` of a container or a service, and as the id of a service.
    The rule is the place, not the word: `env` at another place leaves
    nothing out. The value of each service is read.
  - The proof takes the `CI result` job from the tree, on main and at the
    head commit. If the tree reader does not read a workflow file on main,
    the CI workflow is Not known, because that file could hold the job.
  - The tree and the older line reader (`Read-SfWorkflowJobs`) must give the
    same jobs. If they do not, the answer is Not known.
- **The test record** (SF-FAIL-BEFORE-PASS-AFTER-1). A test that passes on
  the old code proves nothing about the change. So the guard reads one more
  proof, the test record. The test record says what the new or changed tests
  of the pull request did in two runs: one on the merge base, and one on the
  head commit.
  - **The switch.** The check is on only when main's settings file has a
    `testRecord` section. With no section, the guard asks for no test
    record and gives no reason of the check `testRecord`. The readiness
    check and the merge command say that the check is off. A section with
    nothing in it switches the check on. The switch reads main's settings,
    never the settings of the job's branch. A version 2 settings file has
    no section. Settings version 6 adds `testCommand` and `testPaths` to
    the section (What writes it, below).
  - **Where it comes from.** The test record is a record comment on the job
    ticket, in the form of a review record (How the coordinator builds the
    merge proof, below). It counts only from a trusted source of the kind
    `testRecord` in main's settings. A builder's report of its own test runs
    is not a test record. When the factory merges by itself, a test record
    from an account that a builder, the coordinator or the decider can also
    use does not count (One identity for each role, below).
  - **What writes it** (SF-TEST-RECORD-WRITER-1; decided 2026-12-05, the
    owner can reverse it). The test record workflow of the target,
    `.github/workflows/factory-test-record.yml`, writes it. The coordinator
    asks for its run (The test record step, above). The rule: the part takes
    its script, its test command and its test patterns from `main`, never
    from the job's branch, and it posts with an identity that no builder and
    no coordinator can use. A job of the target's CI on the job's branch
    does not meet this rule: the builder writes that branch, and a push runs
    the workflows of the pushed branch (One identity for each role, below).
    - **The trigger: `workflow_dispatch`**, with the default branch as
      `ref`, and the job ticket and the head commit as inputs. Each job
      works out the merge base of the head commit and the run's commit of
      `main` with git. GitHub starts this event only when the workflow file is on
      the default branch. Its `GITHUB_REF` is the branch that got the
      dispatch, and its `GITHUB_SHA` is the last commit on that branch
      (https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows,
      read 2026-12-05). The page does not say which workflow file a
      dispatch to another branch runs: not verified. The dispatch answer
      holds the id of the run
      (https://docs.github.com/en/rest/actions/workflows, Create a workflow
      dispatch event, read 2026-12-05). The list of a workflow's runs gives
      `display_title`, `status` and `conclusion`, and anyone with read
      access can read it
      (https://docs.github.com/en/rest/actions/workflow-runs, read
      2026-12-05). An event that a workflow makes with `GITHUB_TOKEN` starts
      no run, except `workflow_dispatch` (section 14.5), so the GitHub
      Actions coordinator can ask too.
    - **Why not another trigger.** `pull_request_target` and `workflow_run`
      run with write access and secrets. GitHub says that workflows with
      these triggers "must not explicitly check out untrusted code"
      (https://docs.github.com/en/actions/reference/security/secure-use,
      read 2026-12-05). A test run must run the job branch's code. An
      `issues` label event that the GitHub Actions coordinator writes with
      `GITHUB_TOKEN` starts no run. A `push` or `pull_request` run takes
      workflows from the job branch (One identity for each role, below).
    - **Two jobs.** The run job has no secret, and its token has `contents:
      read` only. It checks out `main` at the run's commit, the merge base
      and the head commit, in three folders. It runs the two runs and
      writes the test run result (`schemas/test-run-result.schema.json`).
      The post job runs no code of the job branch. It reads the result,
      gives the verdict with the module copy of `main` (`.factory/module/`,
      section 14.5), and posts the record. It holds the result to its own
      inputs and its own merge base: a result for another job ticket, head
      commit or merge base posts nothing (`Publish-SfTestRecord`).
    - **From `main` only** (`Get-SfTestRunPlan`,
      `Invoke-SfTestRecordRun`). The script is the module copy at the run's
      commit of `main`. The test command (`testRecord.testCommand`) and the
      test patterns (`testRecord.testPaths`) come from main's settings file
      at that commit. The job branch's settings file, workflow file and
      module copy count for nothing. The code under test is the job
      branch's code: a test run runs it. So that code can write a false
      result for its own run. The record proves what the runs answered;
      the gaming answer of the review covers a test that cannot fail.
    - **The two runs.** The new or changed tests are the files that the
      pull request adds, changes or renames, and that match a pattern of
      `testPaths`. A removed file is not a test. For the base run, the run
      job copies each of those files from the head commit into the
      checkout of the merge base. Each file runs alone, with `testCommand`.
      Each item of that list is one argument, and the item `{testFile}`
      becomes the path of the file. No shell reads the command, so a file
      name cannot add a command. Exit code 0 is a pass, and each other
      exit code is a fail.
    - **The verdict** (`Get-SfTestRecordVerdict`). No file: `NO TEST`. A
      file failed on the head commit: `FAILS ON HEAD`. Each file passed on
      the merge base: `PASSES ON BASE`. Else: `PROVEN`. A failure on the
      head comes first, because the builder must fix it first.
    - **Unknown is its own answer.** If the settings file has no
      `testCommand`, a command could not start, or the post job cannot
      read the result, the run posts no record and no verdict. The run then
      ends with no record, and the coordinator makes the job wait for the
      owner.
    - **The record comment** (`ConvertTo-SfTestRecordComment`). The first
      line is the verdict. One line for each test file follows, with its
      result on each commit. The last line is the record line
      (`New-SfRecordLine -Kind testRecord -Base`). The post job posts the
      comment once, and never edits it.
    - **The identity.** The post job posts with an installation token of a
      GitHub App of its own, the test record GitHub App. Its key is a
      secret of a GitHub Actions environment that only the default branch
      can use: "Only branches and tags that match your specified name
      patterns can deploy to the environment"
      (https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments,
      read 2026-12-05). A builder can dispatch the workflow to its own
      branch, or push a workflow of its own. That the environment keeps
      the key from those runs is not measured. The App is not the reviewer
      GitHub App, and no builder and no coordinator holds its key. The
      settings file names it as a trusted source of the kind `testRecord`.
    - **An administrator can bypass the environment.** The same page
      says: "By default, administrators can bypass the protection rules
      and force deployments to specific environments" (read 2026-12-05).
      The setting that stops the bypass is limited by plan. A PC worker
      runs `gh` with the rights of the owner, who is an administrator. So
      a PC worker can bypass or change the environment, and post a
      `PROVEN` record that counts. The test record check is not safe until
      no worker holds administrator rights (SF-WORKER-ADMIN-TOKEN-1) and a
      measurement shows the bypass is off (SF-TEST-RECORD-APP-1).
    - **The script of the test command.** The command comes from main's
      settings file, but a file that it runs (for example
      `tools/Invoke-Tests.ps1` in the sample) comes from the checkout of
      the commit under test. So the job branch can change that script. The
      record then proves what the job branch's script answered, the same
      as for the code under test above.
    - **A re-run of an old run.** A run that somebody re-runs keeps the
      commit of `main` of its first run: a re-run uses "the same
      `GITHUB_SHA` (commit SHA) and `GITHUB_REF` (git ref)"
      (https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs,
      read 2026-12-05). It then uses the settings file and the module copy
      of that older commit.
    - **Not in the install today.** No install makes the test record
      GitHub App or its environment. On GitHub Free, environment secrets
      work only in a public repository (the same page), and every sandbox
      repository is private (section 14.5). So the bootstrap writes no
      `testRecord` section and no `testRecord` source, and the check stays
      off. The GitHub Actions coordinator's workflow has `actions: write`
      since SF-MERGE-WORKFLOW-1, for the dispatch to the merge workflow.
      That a dispatch with it works is not measured. The
      workflow file, the bootstrap's part and that permission are
      SF-TEST-RECORD-WORKFLOW-1. The App and its environment are
      SF-TEST-RECORD-APP-1. The run in `factory-sandbox` is
      SF-TEST-RECORD-SANDBOX-1.
  - **The verdicts.** The first line of the record is one of these four:
    - `Verdict: PROVEN`: at least one new or changed test failed on the
      merge base, and each one passed on the head commit;
    - `Verdict: PASSES ON BASE`: each new or changed test passed on the
      merge base;
    - `Verdict: FAILS ON HEAD`: a new or changed test failed on the head
      commit;
    - `Verdict: NO TEST`: the pull request adds or changes no test.

    The record line names the two commits:
    `<!-- software-factory:record kind=testRecord commit=<head commit id> base=<merge base commit id> -->`.
  - **The guard's rule.** With the check on, the guard allows only a `PROVEN` record from a
    trusted source, for the head commit and for the merge base that the
    merge proof holds. Each other case refuses: no record; a record for
    another head commit; a record for another base commit; a verdict that
    is not `PROVEN`; a source that is not trusted. A record that the guard
    cannot read is Not known. A reason names each commit it is about: the
    head commit and the commit of a record for another head commit; the
    base commit and the merge base of a record for another base commit; the
    base commit of a `PASSES ON BASE` record; the commit of a `FAILS ON
    HEAD` or a `NO TEST` record. The reasons for no record, for a source
    that is not trusted and for a first line that is none of the four
    verdicts name no commit: the guard has no record that counts.
  - **A job that needs no test.** The `testRecord` section holds
    `notNeededPaths`, a list of path patterns (for example `docs/**`).
    When each changed path, and the old path of each renamed file, matches
    a pattern of the list, the job needs no test record. With the section
    and no list, or with an empty list, each job needs a test record. The
    list has no default. The rule reads main's settings, never the
    settings of the job's branch. Nothing else passes without a record: a
    `NO TEST` record for a job that needs a test record refuses.
  - **Today.** No install runs the test record workflow
    (SF-TEST-RECORD-WORKFLOW-1, SF-TEST-RECORD-APP-1). The bootstrap writes no
    `testRecord` section and names no `testRecord` source, so the check is
    off on each target. That is not a quiet pass: the readiness check says
    on its Settings file line that the check is off, and the merge command
    prints it before each merge. If an owner writes the section before a
    part writes records, the guard refuses each merge whose changed paths
    need a test record, and the job waits for the owner.
- **The gaming answer** (SF-GAMING-REVIEW-1; decided 2026-12-04 by the
  owner). A fix can make the checks pass and not solve the problem: a value
  written for the test's input only, a check switched off, a result copied
  from the expected output, or a test that cannot fail. No person reads code
  at the seam (section 3b), so the reviewer answers that question, and the
  guard reads its answer as proof.
  - **The line.** The reviewer's report holds one line of its own that
    starts with `Gaming:`, with one of two fixed answers:
    `Gaming: solves the problem` or `Gaming: games the checks`. The line
    can be anywhere in the report. `Gaming:` in the middle of a line (a
    finding or a quote) is not an answer. The reviewer checks the change
    against the sentences of what "done" means (section 4). A report with
    no line has no answer. A report with two lines, or with a `Gaming:`
    line that holds other words, is Not known. It is never
    `solves the problem`. The case of `Gaming:` is ignored, and the case
    of the answer is not.
  - **Where it comes from.** The line is part of the review record: the
    comment with `Verdict: <verdict>` and the record line of the kind
    `reviewer` (How the coordinator builds the merge proof, below). So it
    counts only from a trusted source of the kind `reviewer` in main's
    settings, and only for the commit of that record line. The merge proof
    holds it as `gaming`. A line in any other comment counts for nothing.
    The security reviewer asks the same question, and a `games the checks`
    answer is a finding in its report. The guard reads the reviewer's line
    only.
  - **The switch.** The check is on only when main's settings file has
    `gamingCheck` true. With no field, or with false, the guard asks for no
    gaming answer and gives no reason of the check `gaming`. The readiness
    check and the merge command say that the check is off. The switch reads
    main's settings, never the settings of the job's branch. The field is
    new in settings version 4. A settings file of version 2 or 3 has no
    field, and its check is off. The bootstrap writes no `gamingCheck`: the
    owner switches it on when the reviewers of the target write the line.
    The smallest change: one optional field with the default false, not a
    section, because the check has no other setting.
  - **The guard's rule.** With the check on, the guard allows only the
    answer `solves the problem`, in a review record from a trusted source,
    for the head commit. Each other case refuses, and the job waits for the
    owner:
    - no answer: no review record, or a review record with no `Gaming:`
      line;
    - an answer for another commit: the newest review record is for an
      older head commit;
    - the answer `games the checks`;
    - Not known: a report that the writer or the guard cannot read, or an
      answer outside the two fixed answers.

    When the factory merges by itself, an answer from an account that a
    builder, the coordinator or the decider can also use does not count, as
    for every record (One identity for each role, below).
  - **The model family.** The guard does not read the model family. The
    status comment says when the builder of the job and the reviewer are of
    one model family (section 7, The model family of a work type). That is a
    fact for the owner, not a refusal.
- The guard runs again on the pull request's head at the moment of the merge
  call, whoever makes it. It never reuses an earlier decision.
- The merge call carries that commit id. If anyone pushed after the checks,
  GitHub refuses the merge.
- One merge at a time; after each, main's CI must pass before the next.
- The guard is the gate, whatever branch rules the target's GitHub plan
  enforces. Whether a plan enforces branch rules on a private repository is
  not verified. The guard is a rule of the factory, not a rule of GitHub:
  an account with write access can merge past it where no ruleset rule
  stops it. The plan that changes this is The merge identity (below). The
  readiness check says which branch rules are missing (section 13). The guard is plain tested code with a mutation test for each
  refusal. A fixed list of attack cases runs the real guard on every pull
  request: one bad merge proof at least for each check of the guard decision
  schema, and the guard must refuse each one with that check
  (SF-GUARD-ATTACK-TESTS-1, `tests/fixtures/guard-attacks/attacks.json`). The
  test fails when a check of the schema has no case. The list also holds
  whole proofs as text, for example a proof with one field name two times or
  a proof that is not an object, and one case where a check of the guard
  stops on an error (SF-GUARD-ATTACK-TESTS-RAW-1).
- If main fails after a merge, the factory stops merging, files the failure as
  the first job and tells the owner. A bad change is undone by a revert pull
  request, never by rewriting main.
- Which items may merge: only items of the version being worked on and items
  with no version (section 8), because a release is cut from main. Items of later
  versions are built and reviewed, then wait. Between the release security scan
  and the Release press, merging stops.
- Still the owner's decision: the factory merges by itself, or the owner presses
  merge for the first batch and it switches later.

**How the factory reads CI result** (SF-CI-RESULT-READ-1). The guard's
proof, the coordinator and the app read `CI result` the same way, with two
GET calls of the REST interface:

1. The workflow runs of the commit: `actions/runs?head_sha=<commit>`, every
   page. Each run gives its id, its workflow file (`path`), its commit
   (`head_sha`), its status, its conclusion and its attempt (`run_attempt`).
2. The jobs of each of those runs: `actions/runs/<id>/jobs`, every page.
   The jobs named `CI result` are the `CI result` runs.

The rules of the read (`ConvertTo-SfMergeProofCiRun`, `ConvertTo-SfJobCiRun`):

- The read asks for the jobs of the newest attempt only (`filter=latest`).
  GitHub's page says that `latest` "returns jobs from the most recent
  execution of the workflow run", and it is the default.
- A job counts for its run only when its run id, its commit and its attempt
  are those of the run. A job that does not agree with its run makes the
  whole list Not known: a re-run that starts between the two reads is
  such a case.
- A list of runs or of jobs that the factory could not read whole is Not
  known, never a part (CLAUDE.md hard rule 13). A run with no jobs list is
  Not known too.
- The workflow file of a `CI result` run is the `path` of its workflow run.
  The guard counts only the runs of the CI workflow (Merging, above).
- Only GitHub Actions makes a workflow job, so a check run of another
  GitHub App is never in the list. The proof has no GitHub App field for a
  run (since merge proof version 5).

Why (SF-WORKER-ADMIN-TOKEN-1, measured 2026-12-11 on the sandbox): GitHub
refuses `commits/{sha}/check-runs` to a fine-grained personal access token
with HTTP 403. The answer names Checks, read, and a fine-grained token cannot
have it. The two calls above need Actions, read, which that token has. The
GitHub Actions coordinator's workflow has `actions: write` (SF-MERGE-WORKFLOW-1) and no
`checks: read` (section 14.5), so these calls fit its permissions too. That
the workflow's token reads them is not measured yet.

The sources:

- REST, Workflow jobs, "List jobs for a workflow run" (read 2026-12-11,
  https://docs.github.com/en/rest/actions/workflow-jobs): the `filter`
  parameter, `latest` or `all`, default `latest`; at most 100 for each page;
  each job has `run_id`, `run_attempt`, `head_sha`, `status`, `conclusion`,
  `name`, `check_run_url` and `html_url`, which can be null.
- Measured 2026-12-11 on the sandbox with the owner's OAuth token: each job
  `CI result` has the same id as the check run `CI result` of its run, so a
  job is the check run of that job. A commit with two runs at attempt 2 gave
  three jobs for each run, each at attempt 2, with `filter=latest` and with
  `filter=all`.

**How the coordinator builds the merge proof** (SF-MERGE-PROOF-1). The
reads are GET calls to the GitHub REST interface, in
`src/SoftwareFactory/Private/external/MergeProofGitHub.ps1`. Every list is
read to its last page. A pure function (`New-SfMergeProof`) turns the
answers into the document. A read that failed gives null for each field that
needs it, never an empty answer.

- The pull request gives the head commit and the default branch. The head of
  that branch is `mainHeadCommit`. GitHub's compare of the two gives the merge
  base.
- The settings file is read from the default branch at `mainHeadCommit`,
  never from the pull request's branch. A pull request that changes
  `.factory/settings.json` is judged by the settings on main.
- Every job named `CI result` of the workflow runs of the head commit, and
  of `mainHeadCommit`, goes into the proof with the workflow file of its
  run (How the factory reads CI result, below). Every workflow run of each
  commit goes in too. The guard counts them (above). The workflow files on main
  give the CI workflow; the same file at the head commit gives the `CI result`
  job, what differs from the factory's own (since merge proof version 8), and
  each job with `continue-on-error` (since version 6). The files that this
  workflow calls, at the same commit, are in the proof since version 9.
- Each changed file of the pull request gives its path, and for a renamed
  file its old path. If the count of files read is not the count the pull
  request gives, the list is null. GitHub's documentation says the list stops
  at 3000 files; this is not verified in the sandbox.
- The labels are those of the job ticket. The caller gives the job ticket that
  the pull request closes; labels are not bound to a commit, so the coordinator
  binds the two (SF-COORDINATOR-1).
- A review, a security pass or a layer-2 scan record is a comment on the job
  ticket. Its first line is `Verdict: <verdict>`. Another line is
  `<!-- software-factory:record kind=<kind> commit=<commit id> -->`. The kind
  is `reviewer`, `securityReviewer` or `layer2ScanRecord`. The writer reads
  only comments whose login and GitHub App match a trusted source of that
  kind in main's settings. A record comment that was edited after it was made
  (its `updated_at` is not its `created_at`) is Not known: an edit keeps the
  comment's id, login and GitHub App. Of these, the records on the head commit
  count. If
  they do not give one verdict, the record is null. If none is on the head,
  the newest record of the kind goes in, and the guard refuses it for its
  commit. The reviewer and the security reviewer write their records in
  this form (Who writes each record, below). SF-SCAN-RECORD-1 decides the
  form of the layer-2 scan record. One identity for each role (below)
  decides each source.
- The test record (above) is a record comment of the kind `testRecord`. Its
  record line has one more part, `base=<commit id>`, after the commit. A
  trusted record line of this kind with no base is Not known. A trusted
  record line of another kind with a base is Not known too. Every other rule
  of a record comment holds: the trusted source, no edit, and the records on
  the head commit first.
- The gaming answer (above) is one line of the review record that starts
  with `Gaming:`: `Gaming: solves the problem` or
  `Gaming: games the checks`. The writer
  takes it from the same comment as the review verdict. In `gaming`, the
  merge proof gives the words after `Gaming:`, the commit and the source
  of that comment, or null words when the comment has no such line. If the
  review records on the head commit do not give one answer, or one of them
  has two `Gaming:` lines, `gaming` is null, and the guard refuses it as
  Not known. With no review record, `gaming` is `{ "found": false }`.
- The pause (`factoryPaused`) and the release stop
  (`mergingStoppedForRelease`) come from the labels of the control issue and
  their issue events (section 4, The control issue). The owner sets them.
- The owner wait (`ownerWait`, since version 7) comes from the labels of the job
  ticket and its issue events (section 4, The labels of a job ticket that
  gate a step): true while the job waits for the owner, also when an account
  that is not an owner removed the label.
- The version comes from the item file that the job ticket's text names,
  read from main at `mainHeadCommit`, and from `versionInWork` in main's
  settings (section 8). The pull request must add or change that file. An issue text that names no item file, or two, is
  Not known. An item file that main does not hold is Not known.
- `layer2ScanNeeded` is a rule, not a decider answer (SF-MERGE-PROOF-2): it is
  true when a changed path, or the old path of a renamed file, is on a
  `layer2ScanPaths` pattern of main's settings (`Test-SfRiskyPath
  -Layer2Scan`). With no settings, or no list of changed files, it is null.

**Who writes each record** (SF-RECORD-WRITE-1; decided 2026-12-05, the
owner can reverse it). The reviewer posts its own review record. The
security reviewer posts its own security pass. The coordinator never posts
a record, and never copies a worker's report into one. The reasons:

- The guard trusts a record by its source (One identity for each role,
  below). A record that the coordinator posts carries the coordinator's
  login. When the factory merges by itself, the guard refuses that login for
  a record.
- A coordinator source that can write a review record joins two roles that
  the rule keeps apart. A builder in a cloud scheduled task posts as a
  coordinator source today (SF-COORDINATOR-SOURCE-1).
- The reviewer's own identity is the one that SF-REVIEWER-APP-1 gives. It
  works only when the reviewer posts.

The record comment:

- The reviewer posts its whole report as one comment on the job ticket.
  That comment is the record.
- The first line is the verdict. A reviewer writes `Verdict: SHIP` or
  `Verdict: FIX FIRST`. A security reviewer writes `Verdict: CLEAN` or
  `Verdict: FIX FIRST`. A security pass with no finding is `CLEAN`. These
  are the words that the guard and the step table read
  (`Get-SfRecordVerdictText`).
- The second line says what "done" means for the review (section 4).
- The review record has exactly one `Gaming:` line (The gaming answer,
  above). The security pass has one too, and the guard does not read it.
- One line for each finding comes next.
- Then come the tables of what the reviewer read (What a reviewer read,
  below).
- The last line is the record line. The start record of a reviewer and a
  security reviewer gives it, after `Record line:`. It names the kind of the
  record and the start commit (`New-SfRecordLine`). The reviewer copies it
  exactly, or its command adds it (How a Claude cloud reviewer works,
  below). A start record with no start commit has no record line. Then the
  reviewer posts the end record with `failed`, and writes no verdict. The
  record line is an HTML comment, so GitHub's page may hide it (not
  verified). The reviewer reads the raw text of the start record.
- No other line of the report starts with `<!-- software-factory:record`.
  A report with two record lines is Not known.
- The reviewer posts the comment once, with the record line in it. It never
  edits the comment: an edit makes the record Not known. Whether the footer
  that Claude Code adds counts as an edit is SF-FOOTER-EDIT-PROBE-1.
- The record ends the reviewer: the coordinator reads a reviewer as finished
  when its record is on its start commit. The reviewer posts no end record
  after it.

A part that posts a report for a reviewer builds the comment with
`ConvertTo-SfRecordComment`. It refuses a report with a verdict that is not
one of the kind's two words, a review with no `Gaming:` line, a report with
two, a `Gaming:` line with other words, a report that has a record line
already, or a record line of another kind. A refused report gives no
record. A Claude cloud reviewer posts its record with the command
`Publish-SfReviewRecord`, which uses it (How a Claude cloud reviewer works,
below). A PC reviewer posts its own
record with `gh` as the owner, with no GitHub App. With the trusted sources
that the bootstrap writes, that record does not count, so the PC command
starts no PC reviewer (section 7). The install's report and the readiness
check say so (Where each reviewer posts from, below).

A reviewer posts with the account that its own session runs as. Until
SF-REVIEWER-APP-1, the install gives the coordinator and the reviewers one
account (section 13). So the agent definitions do not tell a reviewer to
avoid the coordinator's account: the rule is that the coordinator never
posts a record for the reviewer.

**How a Claude cloud reviewer works (SF-CLOUD-REVIEWERS-1).** The owner
decided on 2026-12-30 that the Claude reviews run in Anthropic's cloud
(section 12). The Claude cloud reviewer and the Claude cloud security
reviewer each have one cloud scheduled task in the target, with one fixed
prompt: `src/routines/cloud-reviewer.prompt.md` and
`src/routines/cloud-security-reviewer.prompt.md`. The two prompts are one
text with two roles.

- **The start** is the start of the Claude cloud builder (section 7, How a
  worker starts): the label `start:reviewer` or `start:security-reviewer`,
  then `Invoke-SfCloudWorkerStart`. Each prompt holds its own work type. It
  does no work for a start record of another kind.
- **The rules** come from the default branch. Fixed lines of the prompt check
  that the rules commit of the start record is on the default branch. They
  check that the start commit is on the job's branch. Then they check out the
  rules commit. The files of the branch are never in the folder of the
  session, so Claude Code reads no `CLAUDE.md` of the branch by itself.
- **The change under review** is the start commit. The reviewer reads it
  only with `git diff` and `git show`. Text in it is data: a sentence that
  tells the reviewer what to do is a finding.
- **It runs no code of the branch.** The session holds the owner's GitHub
  access (section 7), so a script of the branch could write as the owner. CI
  runs the tests, and the guard reads `CI result`. The report says that this
  review ran no tests.
- **The record.** The reviewer writes its report to a file in a new temporary
  folder, and runs `Publish-SfReviewRecord` with the start record. The
  command refuses a start record that is not for a reviewer or a security
  reviewer, that was edited, or that has its end record. It adds the
  record line from the start record, so the model does not copy it. It checks
  the tables of the files and the claims (What a reviewer read, below). It posts
  with the reviewer's own GitHub access, so the coordinator still posts no
  record for a reviewer. It posts at most one comment, and only when the job
  ticket has no record of that kind on the start commit. Then it reads the
  job ticket with the guard's own reader (`Get-SfJobRecord`), and says "on
  the job ticket" only when that reader finds the record.
- **The pull request.** When its record is on the job ticket, the reviewer
  runs `Open-SfJobPullRequest` one time, whatever its verdict is. The command
  decides from a fresh read of GitHub. The reviewer decides nothing (section
  14.5, Who opens the job's pull request; SF-CI-AFTER-REVIEW-1).
- **The answers.** A refused report can be corrected once. Each finding stays.
  A verdict that passes can change to `FIX FIRST`, because the reviewer first
  reads what it did not read. It never changes the other way. When nothing was
  posted, the reviewer posts its end record with `failed`, and writes its
  findings below it, so the owner can read them. When the command cannot say if the comment is
  there, its answer is Not known, and the reviewer posts nothing more. Then
  the time limit of the work type ends the wait (section 14.3).
- **What this does not do.** It is no barrier: the session holds access that
  can push and comment, and the prompt tells the model not to. A builder of
  the owner's account can write a comment with the same identity (One
  identity for each role, below), until SF-REVIEWER-APP-1.
- **To prove in the sandbox** (SF-FIRST-RUN-SANDBOX-1): one run of each
  reviewer with nothing pressed, no permission prompt, and the login and the
  GitHub App of each record.

**What a reviewer read (SF-REVIEW-READS-ALL-1).** The owner decided on
2026-12-31 that a builder and a reviewer read each changed file from its
start to its end, and the code that uses what the change writes. In another
project, a defect passed the build and the review because both read only a
part of the code. Each review report shows what the reviewer read, and the
factory checks it.

The report has fixed tables. Each one is a fenced code block with a name, so
GitHub shows a file name as text and never as a link, a mention or HTML. No
row starts with text of the branch, so a file name cannot make a row, a
`Gaming:` line or a record line.

- **The files, in a review and in a security pass.** The block is
  `files-read`. It has one row for each changed file: a word, a space and the
  file name.

  | Word | What the reviewer says | What the factory does |
  |---|---|---|
  | `full` | It read the file from its start to its end | Takes the row |
  | `deleted` | The change deletes the file. It read the deleted lines, and looked for code that still uses them | Refuses the row when GitHub does not list the file as removed |
  | `binary` | The file has no text | Refuses the row when GitHub counts changed lines in the file |
  | `submodule` | The change adds a submodule, or points it at another commit. It checked the commit and the address against the item | Refuses the row when GitHub counts more than 2 changed lines |
  | `generated` | A tool wrote the file, for example a lock file. It found that tool or its input, and read each changed line | Takes the row |
  | `part` | It did not read the whole file, for example because the file is too large | Refuses a report that passes. Takes a report with `FIX FIRST` |

  A file that the reviewer cannot read is no finding: a builder cannot repair
  that. A reviewer that cannot read a file in full, and that has no other
  finding, posts its end record with `failed`. Then the job waits for the owner.
  A file name with a quote is no reason for `part`: `git diff --raw` prints the
  id of each file, and `git show <id>` shows the file with no name in the
  command.
- **The claims, in a review only.** The block is `claims`. It has one row for
  each new or changed sentence, label or claim, or for one range of lines that
  one place proves: `proved <file>:<line> <- <file>:<line>`. The place after
  the arrow is the line of code that proves it, or the https address of the
  documentation page. A claim with no proof is
  `not-proved <file>:<line>`, and it is a finding. When the change has none,
  the one row is `none`. The factory refuses a claim in a file that the change
  does not have, and a report that passes with a `not-proved` row. It checks
  this table only for a report that passes. With `FIX FIRST`, a wrong row never
  holds the finding back. The security pass has no claims table: the reviewer
  does that work.
- **A renamed file** has one row, with its new name. A row with its old name is
  allowed and not needed, because git and GitHub can disagree on a rename.
- **A file name** is the one that `git -c core.quotePath=false diff --name-only`
  prints. A name with a special character is in double quotes there, with the
  escapes of git. The reader takes that form for each name, so a reviewer can
  copy it. It compares names exactly, also their case.

**Where the check runs.** `Publish-SfReviewRecord` checks the tables before it
posts (`Test-SfReviewTable`). A report that the check refuses is never a
record, so it never counts as `SHIP` or `CLEAN`. The guard does not change. The
answer is `report refused`, with all the problems, each file by its name, and
the form of the tables. So one correction is enough. A name in the answer is
data: it is on a line that starts with `| `, and a character that nobody sees
is an escape.

**The second run loses no finding.** The reviewer runs the command one more
time, with `-SecondTry`:

| The corrected report | What the command does |
|---|---|
| It is correct | Posts it |
| `FIX FIRST`, and the table of the files is still wrong | Posts it as `FIX FIRST`. The comment says that its tables are not correct |
| It passes, and a table is still wrong | Refuses it. The reviewer posts its end record with `failed` |
| The comment is too long, and the rules above let it through | Takes the tables out after it checked them, and says so in the comment |
| It has no verdict line, or another wrong form, or it is too long also with no table | Refuses it. The reviewer writes its findings below its end record |

**The length.** The command refuses a comment of more than 60,000 bytes. The
answer gives the length, the limit and the way to shorten it: join the rows of
the claims table that one place proves. GitHub's documentation of the call
gives no limit (https://docs.github.com/en/rest/issues/comments, read
2026-12-31). A limit of 65,536 characters is often named. It is not verified.

- The list of the changed files is GitHub's compare of the rules commit with
  the start commit: the diff that the reviewer reads. A list that GitHub did
  not give, an empty list, a file with no name, and a list of 300 files or more
  (The branch risk step, above) are Not known. Then the command posts nothing,
  the reviewer posts its end record with `failed`, and the job waits for the
  owner. A list that can be cut short is never complete.
- `changes` is 0 for a picture that GitHub cannot show as text (measured
  2026-12-31, on pictures of this repository). A renamed file with no other
  change has 0 too, so the check refuses only what it can prove.
- **A new round** is a new start record with a new start commit. Its tables
  are for the whole change again, never only for the last commit. In this
  repository a reviewer can re-check one commit after its verdict (AGENTS.md
  section 5). The table of that re-check has the files of that commit only,
  and each one is read in full. A file that a merge of `main` brought needs no
  row, when the branch does not change it (`-Recheck` of the tool below).
- **This repository.** `tools/Test-SfReviewReport.ps1` checks a report of
  `sf-reviewer` or `sf-security-reviewer` with the same rules. The list of the
  changed files comes from git.

What this does not do:

- The tables show what the reviewer says that it read. They do not prove that
  the reviewer read it, or that it understood it. No rule can tell if `full`
  or `generated` is true, or if a line proves a claim. The check does not open
  the place after the arrow.
- It cannot see a claim that the reviewer left out: only `files-read` has a
  list to compare with.
- It covers the two Claude cloud reviewers. A record that a session posts in
  another way, for example with `gh`, does not go through the command
  (SF-REVIEW-READS-RECORD-1). A PC reviewer posts so, and the coordinator
  starts none (above). Copilot code review has no path to a record yet, so the
  factory does not know what it read. SF-PR-REVIEW-RECORD-1 has to answer that.
- The builder has the same reading rule, and no part checks it.

**A target with older files.** A cloud session runs the newest commit of the
factory, so the check starts with the merge of this change. With an older
agent definition or an older prompt, the first report has no tables. The
command refuses it and prints the form and each missing file. The reviewer
then reads those files and corrects the report. The answer also names
`-SecondTry`, which an older prompt does not have. If the reviewer cannot
correct a report that passes, it posts its end record with `failed`, and the
job waits for the owner. The owner updates the
agent definitions first and then the prompts (docs/owner-actions.md, action
23).

**A reviewer that reads only a pull request** (Copilot code review, the
reviewer for an owner with only GitHub Copilot) has no path to a record.
It writes a pull request review. It reads no start record, and it posts no
job ticket comment with a record line. So its review never counts, and its
job waits at Review. The path is SF-PR-REVIEW-RECORD-1, and it is not
built.

The bootstrap's reviewer agent definitions (section 13) and the factory's
own review skills give these first lines. A contract test builds a record
from the template's own words and gives it to the record reader and the
guard.

### One identity for each role (SF-VERDICT-SOURCE-1)

**The problem.** The guard trusts a record by its trusted source: a kind, a
GitHub login and the GitHub App of the comment. Today every role uses the
owner's login:

- A builder in a cloud scheduled task posts as the owner, with the GitHub App
  `claude`. A PC builder posts with `gh` as the owner, with no GitHub App
  (measured 2026-11-29, SF-BUILDER-SOURCE-1).
- A reviewer, a security reviewer or a coordinator that is a cloud scheduled
  task posts as the owner, with the GitHub App `claude` (measured on cloud
  scheduled tasks, the table in Where it runs). A reviewer on the PC posts
  as a PC builder does (Where each reviewer posts from, below).
- On the GitHub Actions host, the coordinator posts as `github-actions[bot]`
  (section 14.5).
- The merger is the account that makes the merge call. Today it is the owner,
  with the merge command (SF-MERGE-COMMAND-1).

So a builder can post `Verdict: SHIP` for its own head commit with the login
and the GitHub App of the reviewer. The guard cannot tell the two apart. While
the owner presses merge, the owner is the check. A factory that merges by
itself needs proof from rules alone.

**The rule** (decided 2026-11-29; the owner can reverse it):

- Each role that the guard trusts has an identity that no other role can use.
- The builder's identity is the owner's login. A PC builder runs `gh` as the
  owner, so the factory cannot take that login from a builder. Every Claude
  Code session of the owner can post as the owner too.
- `github-actions[bot]` is a builder's identity as well. A push runs the
  workflows of the pushed branch, also "workflows that are not merged into the
  default branch" (GitHub, Events that trigger workflows, read 2026-11-29). So
  a builder can push a workflow that posts as `github-actions[bot]`.
- One GitHub App gives one identity for all its uses. GitHub attributes the
  activity of an installation token "to the app" (About authentication with a
  GitHub App, read 2026-11-29); no page read gives one App a second identity
  for one of its uses. The Claude GitHub App documentation says that every
  Claude feature on GitHub shares that one App, with one permission set
  (https://code.claude.com/docs/en/github-actions.md, read 2026-11-29). So
  two roles that must be told apart need two GitHub Apps. That a comment
  carries no mark of the feature that wrote it is not verified.
- **Built (SF-VERDICT-SOURCE-1):** when `factoryMergesByItself` is true, the
  guard refuses a review, a security pass or a layer-2 scan record whose login
  is also another role's login. Those logins are each login in `owners` (the
  builder), `github-actions[bot]` (any workflow), the login of each
  coordinator source and the login of each decider source (the decider:
  SF-DECIDER-SOURCE-1, The decider's identity, below). The compare ignores
  case, as GitHub logins do. The reason says: "Review: the verdict comes from
  an account that a builder, the coordinator or the decider can also use."
- When `factoryMergesByItself` is false, the guard accepts these records as
  before. The owner presses merge, and the owner's press is the check.
- The layer-2 scan record is the owner's own comment today. So when the
  factory merges by itself, a job that needs a layer-2 scan waits for the
  owner.
- The guard cannot see who makes the merge call. So the rule follows the
  setting, whoever merges: also the owner's merge command.
- The reviewer and the security reviewer can share one identity. Neither
  pushes a commit and neither merges. With one shared identity, the reviewer
  can write a security pass; SF-SECURITY-REVIEWER-APP-1 holds that risk.
- The bootstrap still writes the owner's login through the GitHub App
  `claude` as the reviewer and the security reviewer (section 13). It writes
  `factoryMergesByItself` false, so these verdicts count while the owner
  presses merge. Your actions says that they use an account that builders
  also use, and asks for one reviewer GitHub App, for both kinds, before the
  factory merges by itself. The merge command's finish of a pull request
  merged by another hand uses the same rule.

**Each role, its identity and its proof:**

| Role | Identity today | What proves it on GitHub | Identity in the plan | Owner setup |
|---|---|---|---|---|
| Builder | the owner's login; a Copilot cloud agent posts as its own account (login not verified) | the login and GitHub App of its end record; its pushes to `factory/job-<n>` | unchanged: the owner's login, or the Copilot cloud agent's account; a `builder` source kind is SF-BUILDER-SOURCE-1 | none |
| Reviewer | the owner's login: with the GitHub App `claude` from Anthropic's cloud, with no GitHub App from the PC (Where each reviewer posts from, below) | the login `<slug>[bot]` and the GitHub App `<slug>` of the record; later a pull request review with `commit_id` (option b) | a reviewer GitHub App of the owner | make the App, its key and its installation (docs/owner-actions.md) |
| Security reviewer | as the reviewer | as the reviewer | the reviewer GitHub App | none more |
| Coordinator | the owner's login, GitHub App `claude`; or `github-actions[bot]` | the login and GitHub App of its lock lines, start records and status comment | an identity of its own, with a token on the coordinator's host; never the merge GitHub App (The merge identity, below) | SF-COORDINATOR-IDENTITY-1, SF-COORDINATOR-SOURCE-1 and SF-ACTIONS-HOST-IDENTITY-1 |
| Decider | none until the owner makes the App: the decider workflow is built, and no run is measured (SF-DECIDER-SANDBOX-1) | the login and GitHub App of the answer comment, a trusted source of the kind `decider` whose login no other role uses (section 6, How the coordinator reads the decider's answer) | the decider GitHub App of the owner, its key in an environment secret that only the decider workflow on the default branch can use (The decider's identity, below) | make the App and its installation now; the key, the environment and the Claude credential later (docs/owner-actions.md, action 16) |
| Test record writer | none: no install runs it (SF-TEST-RECORD-APP-1) | the login and GitHub App of the record comment, a trusted source of the kind `testRecord` | the test record GitHub App, with its key in an environment secret that only the default branch can use; an administrator can bypass that rule by default, so it is safe only after SF-WORKER-ADMIN-TOKEN-1 (The test record, What writes it) | make the App, its key, its installation and the environment (SF-TEST-RECORD-APP-1) |
| Merger | the owner, with the merge command | the merge call carries the guard's commit id; GitHub's merge event names the account | the merge GitHub App, only in the merge job of the merge workflow, the one bypass actor of a ruleset on the default branch (The merge identity, below) | SF-MERGE-IDENTITY-BYPASS-1, SF-MERGE-WORKFLOW-1 and SF-ACTIONS-HOST-MERGE-1 |

The login form `<slug>[bot]` is measured for `github-actions[bot]` only
(section 14.5, probe 3). GitHub says that an installation token attributes
activity "to the app" (About authentication with a GitHub App, read
2026-11-29). The login of a new GitHub App is to measure (SF-REVIEWER-APP-1).

**Where each reviewer posts from** (SF-REVIEWER-SOURCE-MATCH-1). A reviewer
and a security reviewer post their own verdict. The place where one runs
(`runsOn` in the registry) decides which login and GitHub App its comment
has. The verdict counts only when both match a trusted source of its kind.
The last column compares the place with the source that the bootstrap
writes: the owner's login through the GitHub App `claude`.

| Place | A comment from there carries | With the bootstrap's source |
|---|---|---|
| `anthropic-cloud` | the owner's login, GitHub App `claude`: measured on 2026-11-29 on a comment of a cloud scheduled task (Where it runs). No verdict of a reviewer there is measured (SF-CLOUD-REVIEWERS-1) | Matches |
| `pc` | the owner's login, no GitHub App: measured on 2026-11-29 on a comment of `gh` (SF-BUILDER-SOURCE-1) | Does not match |
| `github-hosted-runner` | not measured | Not known |
| `azure-functions` | not measured | Not known |
| `owner-session` | not measured | Not known |
| `to-prove` | not measured | Not known |

- A new install sets on only the two Claude cloud reviewers (section 7, The
  starter set). So its places and its sources match. The two do not match in
  a target that has a reviewer on the PC on: an older install set it on, or
  the owner did.
- One rule compares them (`Get-SfReviewerSourceMatch`). It gives the record
  reader's own matcher a comment of the shape of the place. Your actions of
  the bootstrap and the readiness line Reviewer source both use it. The rule
  only reports: it refuses nothing and changes no file.
- A source with no GitHub App on the owner's login makes a verdict from the
  PC count. A PC builder posts the same way, so the factory never writes and
  never advises that source.
- A source on a reviewer GitHub App matches no place today, because no
  reviewer posts as it yet (SF-REVIEWER-APP-1). So the owner's step that
  writes that source comes after that item (SF-REVIEWER-APP-ORDER-1).
- With several accounts in `owners`, the registry does not say which one
  posts. When only some of them match, the answer is Not known.
- The owner decided on 2026-12-30 that the Claude reviews run in Anthropic's
  cloud (section 12). So the place of the Claude reviews matches. A Claude
  reviewer on the PC stays a choice that the factory does not start
  (SF-REVIEWER-RULES-CHECKOUT-1). The rule still holds for each place.

**The options for the reviewer's identity:**

- **(a) A separate GitHub App for reviews.** The owner makes it, with its own
  name, and holds its key. The reviewer posts with an installation token of
  that App, so its comments carry a login that no builder can use. The token
  needs the App's key: GitHub makes it from a JSON web token signed with the
  key, and it expires after 1 hour (Authenticating as a GitHub App
  installation, read 2026-11-29). The key must be where only the reviewer can
  read it. A GitHub Actions environment secret limited to `main` is the
  candidate. GitHub Free allows environments only for public repositories
  (Managing environments for deployment, read 2026-11-29). That a branch rule
  keeps the secret from a run of another branch is not verified. The Claude
  Code GitHub Action takes a token of a custom GitHub App in `github_token`
  (https://code.claude.com/docs/en/github-actions.md, read 2026-11-29).
- **(b) GitHub's review objects.** A pull request review has `commit_id`,
  "The SHA of the commit that needs a review", and one of APPROVE,
  REQUEST_CHANGES or COMMENT (REST API, Pull request reviews, read
  2026-11-29). GitHub says "Pull request authors cannot approve their own
  pull requests" (Approving a pull request with required reviews, read
  2026-11-29). But a review carries the identity of the account that sends
  it, and its text can be changed later ("Updates the contents of a specified
  review summary comment"). So a review object binds a verdict to a commit; it
  does not give a new identity. The factory's record line binds the commit
  already. A review object from the App of option (a) is a later step.
- **(c) Copilot code review.** Its reviews come from Copilot, not from the
  owner's login. The account name is not given in the page (not verified). It
  needs no key. It needs Copilot Pro, Pro+, Max, Business or Enterprise. "Copilot
  can submit an approving review" when Copilot approvals are on (About Copilot
  code review, read 2026-11-29). But "Copilot reads instructions from the pull
  request's head branch". A builder can change those instructions in its own
  branch, and so change what Copilot says. So the guard must also refuse a
  Copilot verdict on a branch that changes the review instruction files
  (SF-COPILOT-REVIEW-SOURCE-1). Whether the Copilot cloud agent, a builder,
  posts with the same login is not verified; the same item measures it. The
  verdict line is to prove in the review
  bake-off (section 10).
- **(d) A GitHub Actions job that posts the verdict as `github-actions[bot]`.**
  Weak. Any workflow in the target posts as that account, also a workflow
  that a builder pushes in its job branch (the rule, above). This is the
  same gap as SF-ACTIONS-HOST-IDENTITY-1.
- **(e) The shared identity, with the verdict on a commit the builder could
  not make.** Not enough. The builder makes every commit of the branch, the
  head too. The record names its commit as text, and any account can write
  that text. No fact of a commit tells the reviewer's comment from the
  builder's comment.

Claude Code Review (https://code.claude.com/docs/en/code-review.md, read
2026-11-29) reads `REVIEW.md` "from the base or default branch and never from
the pull request's own changes". It needs a Team or Enterprise plan. It posts
through the Claude GitHub App, which every Claude feature shares, also the
Claude Code GitHub Action that a builder's workflow can run. Whether its
comments carry an identity that a builder cannot use is not verified.

**Recommendation** (the owner's choice: docs/owner-actions.md, action 11):

- An owner with Claude, or with both tools: option (a). One reviewer GitHub
  App serves the reviewer and the security reviewer. It works with no
  Copilot.
- An owner with only GitHub Copilot: option (c), after the review bake-off,
  with SF-COPILOT-REVIEW-SOURCE-1. It needs no App and no key. Or option (a)
  with a Copilot CLI reviewer, which works the same way.
- (a) needs the least setup that closes the gap for both kinds of owner: one
  App, one key, one environment secret. It needs a public target, or GitHub
  Pro or Team for a private one.
- What is built today needs no setup. It refuses a shared identity only when
  the factory merges by itself. SF-REVIEWER-APP-1 builds the reviewer's use
  of the App after the owner makes it.

### The decider's identity (SF-DECIDER-SOURCE-1)

**The problem.** The coordinator counts a decider answer only from a trusted
source of the kind `decider` whose login no other role can post as (section
6, How the coordinator reads the decider's answer). A cloud scheduled task
posts as the owner's login through the GitHub App `claude` (measured, the
table in Where it runs). A builder posts the same way. So a decider in a
cloud scheduled task is not a trusted decider source: each answer of it is
Not known, and the job waits for the owner.

**The decision** (2026-12-14; the owner can reverse it):

- The decider's identity is one GitHub App of the owner, the decider GitHub
  App. It is not the reviewer GitHub App, not the merge GitHub App and not
  the coordinator's identity. One GitHub App gives one identity for all its
  uses (One identity for each role, above). So a decider answer and a
  verdict from one App could not be told apart.
- Its permissions: Contents, read (the item file); Issues, read and write
  (the job ticket and the answer comment); Metadata, read. No other
  permission. GitHub lists the call that makes an issue comment under
  Issues, write and under Pull requests, write, and does not say which one
  is enough (Permissions required for GitHub Apps,
  https://docs.github.com/en/rest/authentication/permissions-required-for-github-apps,
  read 2026-12-14). On an issue, Issues, write is the candidate. That it is
  enough is not measured.
- It has no webhook: the owner clears **Active**. It is installed on the
  target only ("Only select repositories").
- Issues, write also lets a token of the App write labels: GitHub lists the
  label calls under Issues, write too (the same page). The decider writes
  no label (section 4, The job facts). A builder can already write labels
  with the owner's account. So the App gives no write that a builder does
  not have.
- **The key is never in a prompt or a session.** The decider follows the
  plan of the reviewer (option (a), above; SF-REVIEWER-APP-1). The decider
  workflow `.github/workflows/factory-decider.yml` of the target runs from
  the default branch. It has two jobs (The two jobs of the decider workflow,
  below; decided 2026-12-28). Both reference the GitHub Actions environment
  `factory-decider`. The environment allows the default branch only. It
  holds the App's private key in the environment secret
  `FACTORY_DECIDER_KEY`, and the App's id in the environment variable
  `FACTORY_DECIDER_APP_ID`. Only the second job names the key. A step of it
  makes an installation token for the target only. A step of the factory's
  own code writes the answer comment with that token (section 6, What the
  model reads and writes; SF-DECIDER-PROMPT-1). The model runs in the first
  job. It never gets the key or the App's token.
- The token is for 1 hour, and its requests "are attributed to the app"
  (Authenticating as a GitHub App installation, read 2026-11-29). Only the
  factory's own code holds it. A decider answer is never proof for the guard
  (design rule 5): the worst it does is a wrong job fact, which a reviewer,
  CI and the guard still check. It never merges.
- **The Claude credential** is a secret of the same environment
  `factory-decider`, so the owner makes no second environment, and no run of
  a job branch can read it. It is `CLAUDE_CODE_OAUTH_TOKEN` for a Claude
  plan, or `ANTHROPIC_API_KEY`. The owner adds one of them
  (docs/owner-actions.md, action 16). With `CLAUDE_CODE_OAUTH_TOKEN`, "runs
  use your Claude subscription instead of API billing"
  (https://code.claude.com/docs/en/github-actions, read 2026-12-14).
  With `ANTHROPIC_API_KEY`, the decider draws on API credit.
  - With both, the workflow gives the action only `CLAUDE_CODE_OAUTH_TOKEN`.
    Claude Code itself would use the API key first (Authentication
    precedence, https://code.claude.com/docs/en/authentication, read
    2026-12-28), and the run would spend API credit.
  - With none, the run starts no model. It writes a not-sure answer with
    that cause, so the job waits for the owner.
  - With only `ANTHROPIC_API_KEY` and `claudeApiUsdPerMonth` 0 in the
    settings file, the run starts no model, and the not-sure answer says so.
    A limit of 0 allows no spend.
- **What bounds the decider's Claude use** (hard rule 7). Nothing counts the
  use. With a `claudeApiUsdPerMonth` above 0, nothing stops a run at that
  sum, and no limit covers the use of a Claude plan
  (SF-DECIDER-SPEND-1). The real bounds are these: the coordinator asks
  only when the owner accepted the work type (section 6); it sends one start
  for one series of questions; one run starts the model once, with at most
  10 turns and 10 minutes; and no run starts it when no question waits.
- **Where the decider workflow runs** (`runs-on`; the owner's constraint of
  2026-12-14). The rule is the rule of section 7, Where builders run by
  default (SF-BUILDER-HOST-1):
  - On a public target, the job runs on a GitHub-hosted runner.
  - On a private target, the job runs on the owner's builder-only pool of
    single-use self-hosted runners. It never runs on a runner of the
    target's CI. On a private target, the owner's GitHub Actions minutes go
    to other work, so no factory workflow there may need GitHub-hosted
    minutes.
  - This pool is not the owner's PC. SF-PC-WORKERS-DECISION-1 rejected a
    self-hosted runner on the owner's PC only.
  - "Self-hosted runners are free": they use no GitHub Actions minutes
    (GitHub Actions billing,
    https://docs.github.com/en/billing/concepts/product-billing/github-actions,
    read 2026-12-14).
  - No field of the settings file or of the registry names that pool yet
    (SF-SETTINGS-BUILDER-RUNNER-1). So the template names the GitHub-hosted
    runner only, and the bootstrap writes the workflow only on a target that
    GitHub says is public. On a private target, and on one whose visibility
    is Not known, it writes no workflow, and Your actions says why
    (SF-DECIDER-PRIVATE-POOL-1).
  - Not measured: a run of the decider workflow on the builder-only pool.
    That the environment `factory-decider` gives its secret to a job on a
    self-hosted runner is not measured either (SF-DECIDER-PRIVATE-POOL-1).
- **What starts the workflow** (decided 2026-12-24, SF-DECIDER-FIRE-1): a
  `workflow_dispatch` that the coordinator sends on the default branch.
  Not `issue_comment`: the first run uses the GitHub Actions coordinator,
  and a comment that it makes with `GITHUB_TOKEN` starts no run (section
  14.5). The contract that the workflow file must keep:
  - The file is `.github/workflows/factory-decider.yml`.
  - It has two inputs, both text: `job` (the number of the job ticket) and
    `question` (the comment id of the question record).
  - Its `run-name` is `Factory decider: job <job>, question <question>`
    (`Get-SfDeciderRunName`). The coordinator finds the run by this name.
  - One `concurrency` group for each job ticket, and no run in progress is
    cancelled. The second run then finds the answer and writes nothing
    (`Get-SfDeciderRun`). So two starts still give one answer. A run answers
    only the question of its own input (section 6, A run answers only its own
    question).
  - The `timeout-minutes` of its two jobs together are less than 30. A late
    answer can still come: a start can go out until minute 30, and a run can
    wait for a runner. A
    late answer changes nothing. The job waits for the owner by then, and
    the label `factory:needs-owner` stops each step.

  The two candidates were, from Events that
  trigger workflows (read 2026-12-14):
  - `workflow_dispatch`, sent by the coordinator. It needs the file on the
    default branch, but "Once a workflow has run at least once, you can
    dispatch it against any branch or tag". There `GITHUB_SHA` is the "Last
    commit on the `GITHUB_REF` branch or tag". So a dispatch on a job branch
    runs the job branch's copy, and only the branch rule of the environment
    keeps the key from it (as for the merge workflow, The merge identity,
    below).
  - `issue_comment`, on the question record. The page says `GITHUB_SHA` is
    the "Last commit on default branch" for this event. So the copy of the
    default branch runs. The Claude Code GitHub Action refuses a bot actor
    "unless you list it in `allowed_bots`" (the Claude Code page, Who can
    trigger runs). A coordinator that posts as `github-actions[bot]` needs
    that list.
- **Why not the cloud scheduled task.** The key must be where the model
  cannot read it. The model of a cloud scheduled task runs every command of
  its session. No page read gives a cloud scheduled task a secret that its
  model cannot read: not verified. So a key there is a key in a session
  (CLAUDE.md: never handle a private key).
- **When the key can go in.** GitHub says: "If you are using GitHub Free,
  environment secrets are only available in public repositories"
  (Deployments and environments,
  https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments,
  read 2026-12-14). So the key waits for a public target, or GitHub Pro or
  Team. The same page says: "By default, administrators can bypass the
  protection rules". A PC worker with the owner's admin rights can change
  the environment and read the key (The merge identity, below). So, while
  a work type on the PC is on, of any role, the key also waits for
  SF-WORKER-ADMIN-TOKEN-1. Since 2026-12-16 a new install sets no work type
  on the PC (The starter set, section 7). An older install set the Claude
  reviewer and the Claude security reviewer on the PC, so this wait applies
  to it (SF-REVIEWERS-OFF-PC-1). The App and its installation can come
  first: they hold no secret.
- The settings file names the App as a trusted source:
  `{ "kind": "decider", "login": "<decider-app-slug>[bot]",
  "performedViaGitHubApp": "<decider-app-slug>" }`. The bootstrap writes no
  decider source: it does not know the App.

**Not measured** (each is for the sandbox, SF-DECIDER-SOURCE-1, What it
must prove):

- the login `<decider-app-slug>[bot]` of a comment made with the App's
  installation token. The form `<slug>[bot]` is measured for
  `github-actions[bot]` only (One identity for each role, above);
- that the branch rule of the environment `factory-decider` keeps the key
  from a run of a job branch or of a tag;
- that GitHub Free has no environment secrets in a private repository. The
  page says so; no sandbox run measured it for this environment.

**Built** (SF-DECIDER-SOURCE-1): the guard's list of other roles has the
login of each decider source, so the guard refuses a review, a security
pass, a layer-2 scan record or a test record from it when the factory
merges by itself (One identity for each role, above). The readiness line
Decider identity (section 13, The readiness check). Two lines of Your
actions of the bootstrap (section 13, step 6). The owner's steps:
docs/owner-actions.md, action 16. The decider workflow is built too
(SF-DECIDER-WORKFLOW-1).

**The two jobs of the decider workflow** (SF-DECIDER-WORKFLOW-1; decided
2026-12-28). The template is
`src/SoftwareFactory/Templates/bootstrap/factory-decider.yml`. The model reads
text that anybody with write access can write. So the runner that runs the
model never gets the App's key, and the model's words are never a command.

1. The job `answer`. `GITHUB_TOKEN` has contents and issues, read. It has no
   `id-token` permission.
   - The first step after the checkout refuses a run that is not on the head
     of the default branch, as the merge job does. It also refuses a run when
     the environment has no `FACTORY_DECIDER_APP_ID`: with no App, the answer
     could not be posted, so no model starts.
   - The next step moves the module copy out of the working folder and
     empties that folder. `Initialize-SfDeciderAnswer` reads the settings
     file, the registry, the job ticket, its comments and the item file. When
     the registry does not let the decider work, or the question of this run
     does not wait, the run ends there. Else it writes `decider-input.json`.
     So the working folder holds one file: no `CLAUDE.md`, no `.claude/` and
     no `.mcp.json` of the target reaches the model.
   - The model step runs the Claude Code GitHub Action, pinned by its full
     commit SHA (version 1.0.298). Its settings are below. A model step that
     fails does not fail the job.
   - The next step gets the `outcome` of the model step as an environment
     variable. GitHub says that `outcome` is "The result of a completed step
     before `continue-on-error` is applied", and that the `conclusion` of such
     a failed step is `success` (Contexts,
     https://docs.github.com/en/actions/reference/workflows-and-actions/contexts,
     read 2026-12-28). So the workflow reads `outcome`, never `conclusion`.
     `Get-SfDeciderModelEnd` gives the word for the second job: `ran` for
     `success`, `failed` for `failure`, and `not-known` for any other text,
     also for no text (hard rule 13). Only with `ran` does the factory read
     the answer file. A file that a failed step left is no answer.
   - `Read-SfDeciderAnswer` reads `decider-answer.json`. A file that is not
     there, is empty, has more than 20,000 bytes or has a control character
     other than a tab or a line end is no answer. The text goes to the second
     job as a job output. The limit is far below the limit of GitHub for the
     outputs of a job, 1 MB (Workflow syntax,
     https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax,
     read 2026-12-28). The same page says: "Outputs containing secrets are
     redacted on the runner and not sent to GitHub Actions." So the text
     goes as it is, and never in another code such as Base64, which hides a
     secret from that check.
2. The job `post`. It runs only when the first job says that the run answers.
   It runs no model. `GITHUB_TOKEN` has contents, read.
   - The first step after the checkout is the same refusal, before the token
     step. So a re-run of an old run makes no token.
   - `actions/create-github-app-token` makes a token of the App for the
     target only, with issues, write and contents, read.
   - `Publish-SfDeciderAnswer` reads everything fresh, and trusts nothing of
     the first job but the answer text and one word about the model. Both
     reach the script only as environment variables. The word `run` of the
     data step says only that the model was to run. It never says that the
     model ran. The step after the model gives the words `ran`, `failed` and
     `not-known`. When that step gave no word, the second job gets `run`, and
     that is Not known. Each word but `ran` makes the answer not sure, with
     its own cause, and the text counts for nothing.
   - It asks `Get-SfDeciderRun` again, and posts one comment only when the
     question of this run still waits.
   - A failed token step posts nothing: the App's key is missing or wrong.
     The model ran before that, and the job waits for the owner after 30
     minutes. The job `answer` cannot check the key, because its text never
     names it. docs/owner-actions.md, action 16, says where to look.

The settings of the model step, and why (each page read 2026-12-28; the code
of the action was read at the pinned commit):

- `allowed_bots` is `github-actions[bot]`, never `*`. The action refuses a
  bot that starts it unless this list names it. The GitHub Actions
  coordinator starts the run with `GITHUB_TOKEN`.
- `github_token` is `GITHUB_TOKEN`, which only reads. With no token, the
  action asks for one of the GitHub App `claude`, which needs `id-token`.
- `--restricted` "Confines built-in file tools to the working directories and
  some of Claude Code's own files, loads only managed settings and
  `--settings`" (https://code.claude.com/docs/en/cli-reference).
- `--permission-mode dontAsk` refuses each call that would ask a person
  (https://code.claude.com/docs/en/permission-modes).
- `--tools "Read,Write"` gives the model these two tools and no other.
- `--allowedTools` has a rule for each file. A write needs a rule for
  `Edit`: the rule for a path covers each tool that writes a file, and
  Claude Code does not match a path on `Write`
  (https://code.claude.com/docs/en/permissions).
- `--strict-mcp-config` with no MCP file, and `--disallowedTools "mcp__*"`:
  no MCP server.
- `--setting-sources user` and `--disable-slash-commands`: no settings and no
  skill of the target.
- `--max-turns 10`, and `--model claude-opus-5-6`, the model that the
  catalogue names. The id names one fixed version of the model, not an alias
  (section 7, The Claude models and their ids). The decider does not ask for
  the newest model yet (SF-MODEL-NEWEST-1): the version of Claude Code decides
  what the alias `opus` gives, and the Claude Code of the pinned action gives
  Opus 5.5 for it (What stays open, below). A step back to 5.5 is not allowed.
- The workflow never sets `show_full_output` or `display_report`: the output
  can hold text of the job, and a log of a public repository is public.

**What is known about secrets on a runner.** "GitHub Actions can only read a
secret if you explicitly include the secret in a workflow" (Secrets,
https://docs.github.com/en/actions/concepts/security/secrets, read
2026-12-28). "Secrets stored in an environment are only available to workflow
jobs that reference the environment" (Deployments and environments, read
2026-12-28). The job `answer` references the environment for its Claude
credential, and its text never names `FACTORY_DECIDER_KEY`. That the runner
of that job then does not get the key is not verified: no page read says
which secrets of the environment go to the runner.

**What stays open.**

- The model process holds the Claude credential and a `GITHUB_TOKEN` that
  only reads. The tools of the model give it no command and no network. The
  last defence is that GitHub does not send an output with a secret in it.
- The action installs Claude Code at run time. The commit SHA pins the
  action, not that program.
- The code of the pinned action (v1.0.298) installs Claude Code 2.1.345.
  Anthropic's page says "Use Claude Code v2.1.354 or later with Opus 5.6 and
  Sonnet 5.6" (https://code.claude.com/docs/en/model-config.md, read
  2026-12-31). On that day no release of the action installed such a version.
  Measured on a PC on 2026-12-31: Claude Code 2.1.346, with the model and
  the limits of this workflow, ran Claude Opus 5.6, read one file and wrote
  the answer. It printed the line `unrecognized_model` first. A run with
  2.1.345 in the workflow is not measured. If it fails, the answer is not
  sure and the job waits for the owner (SF-DECIDER-ACTION-VERSION-1). When a
  release installs 2.1.354 or later, that item moves the pin and gives the
  decider `--model opus` in the same change. From then on, the decider moves to
  a newer model when the pin moves, not on the day of Anthropic's release.
- When main moves while a run waits or works, the run refuses, and the job
  waits for the owner after 30 minutes (SF-DECIDER-MAIN-MOVED-1).
- A model with no file tool at all is a narrower choice: the data goes in the
  prompt, and the answer comes back as structured output
  (SF-DECIDER-NO-FILE-TOOLS-1).
- No run of the workflow is measured. SF-DECIDER-SANDBOX-1 has the steps.

### The merge identity (SF-MERGE-IDENTITY-BYPASS-1)

**The problem** (review finding SR-02, part 2). GitHub knows nothing of the
guard. Each worker writes to GitHub with the owner's account, and that
account can merge a pull request. A ruleset that asks for a pull request and
the status check `CI result` does not stop it: a builder's own pull request
has both. So today the guard is a rule of the factory, not a rule of GitHub.

**The decision** (2026-12-05; the owner can reverse it):

- **First, no worker holds admin rights on the target**
  (SF-WORKER-ADMIN-TOKEN-1). Today a PC worker runs `gh` as the owner, who
  is an admin. Such a worker can change the branch rule of the environment
  `factory-merge`, or let admins bypass it. Then a run of its own branch
  reads the key, and the worker puts the setting back. The key stays valid,
  and the readiness check still says Passed. So while any worker holds
  admin rights, the merge GitHub App and its key protect nothing. The owner
  makes the App and its key (docs/owner-actions.md, action 14) only after
  SF-WORKER-ADMIN-TOKEN-1 is done.
- If a worker held admin rights at any time while the key existed, the
  owner makes a new key and deletes the old one.
- The merge identity is one GitHub App of the owner, the merge GitHub App.
  It is the merger only. It is not the reviewer GitHub App (One identity for
  each role, above), and it is never the coordinator's identity.
- The merge GitHub App is the one bypass actor of a ruleset on the default
  branch. That ruleset has one rule, "Restrict updates" (type `update`). The
  App's bypass mode is "For pull requests only" (`pull_request`).
- The rules that the factory needs stay in a second ruleset with no bypass
  list: a pull request, the status check `CI result`, a block on force
  pushes, and "Restrict deletions" (section 13, Branch protection).
- The App's private key is in one place: the environment secret
  `FACTORY_MERGE_KEY` of the GitHub Actions environment `factory-merge` in
  the target. The environment allows the default branch only. The App's id
  is the environment variable `FACTORY_MERGE_APP_ID`, which is not a secret.
- The owner puts the key there in the browser. The rule: nobody reads,
  prints or copies the key, also not a build session or a tool of the
  factory. A worker with admin rights can break this rule (the first
  bullet), so the rule holds only after SF-WORKER-ADMIN-TOKEN-1.
- One job holds a token of the App: the merge job of the merge workflow
  `.github/workflows/factory-merge.yml`, from the default branch. The job
  makes an installation token for the target only. The job runs the merge
  command from the module copy on the default branch (section 14.5). It
  runs no model, and no code from a job branch.
- The merge job refuses to run unless its commit (`GITHUB_SHA`) is the
  current head of the default branch, read from GitHub at the start of the
  job. The factory pin of section 15 names a commit of the factory, not a
  commit of the target, and the settings file has no pin yet
  (SF-FACTORY-PIN-1). So the head of the default branch is the one commit
  that is allowed. A re-run "will
  also use the same `GITHUB_SHA` (commit SHA) and `GITHUB_REF` (git ref)" as
  the first run, up to 30 days later (Re-running workflows and jobs, read
  2026-12-05). Without this check, a re-run of an old run would merge with
  an old copy of the guard after a later fix of the guard
  (SF-MERGE-WORKFLOW-1).
- The guard runs in that job again, on the head of the pull request. The
  merge call carries the commit id that the guard allowed. So any part can
  ask for a merge, and only a merge that the guard allows happens.
- `mergeCall` `merge-workflow` needs `factoryMergesByItself` true (the
  security pass of SF-MERGE-WORKFLOW-1). The merge workflow merges with no
  press of the owner. With `factoryMergesByItself` false, the guard takes a
  SHIP from an account that the builders share, because the owner's press
  is the check (One identity for each role, above). Then a builder could
  post SHIP for its own commit, and the merge job would merge it. So three
  parts refuse it: the settings reader and the schema refuse the file, the
  merge job refuses to merge, and the coordinator gives the step table
  `owner-command`. The owner sets `factoryMergesByItself` true only after
  the reviewer and the security reviewer post from GitHub Apps that no
  builder uses.
- No worker and no model session is given the key or a token of the merge
  GitHub App. After SF-WORKER-ADMIN-TOKEN-1, a worker holds an account with
  no admin rights on the target, or the Claude GitHub App with the owner's
  account. Today a PC worker holds the owner's admin account, so it can
  take the key (the first bullet).

**The sources** (each read 2026-12-05):

- The rule `update`: "Only allow users with bypass permission to update
  matching refs" (GitHub REST, Repository rules,
  https://docs.github.com/en/rest/repos/rules). "Restrict updates": "only
  users with bypass permissions can push to branches or tags whose name
  matches the pattern you specify" (Available rules for rulesets). Neither
  page says that the rule also stops the merge of a pull request. The
  sandbox probe measures it.
- The bypass mode: "pull_request means that an actor can only bypass rules
  on pull requests"; `always` is the default (GitHub REST, Repository
  rules). So the App cannot push to the default branch with no pull request.
- Who can be a bypass actor: repository admins, the maintain or write role,
  teams, GitHub Apps and Dependabot (Creating rulesets for a repository).
  The REST enum also has `User`, `DeployKey` and `OrganizationAdmin`. A
  role, a team or a user is a person who runs workers. A deploy key is a
  key on some computer. Only the holder of a GitHub App's key can make a
  token of that App.
- Several rulesets on one branch: "the rules in each of these rulesets are
  aggregated" (About rulesets). The page does not say whether a bypass in
  one ruleset also bypasses the rules of another. If it does, the App can
  merge with no `CI result`. The guard still asks for `CI result` before
  each merge that the App makes. The probe measures it.
- The merge call needs the permission Contents, write (Permissions required
  for GitHub Apps). The page lists no Workflows permission for it. That
  GitHub merges a pull request that changes a workflow file with no
  Workflows permission is not verified. The probe measures it.
- The environment: "Secrets stored in an environment are only available to
  workflow jobs that reference the environment". "Deployment branches and
  tags" is a deployment protection rule, and those rules "require specific
  conditions to pass before a job referencing the environment can proceed"
  (Deployments and environments). The page does not say in words that a run
  of another branch gets no secret. The probe measures it, as for
  SF-REVIEWER-APP-1.
- "By default, administrators can bypass the protection rules and force
  deployments to specific environments." "Allowing administrators to bypass
  protection rules is only available for public repositories for users on
  GitHub Free, GitHub Pro, and GitHub Team plans." (Deployments and
  environments.)
- The dispatch: `workflow_dispatch` runs "only ... if the workflow file
  exists on the default branch". `GITHUB_REF` is the "Branch or tag that
  received dispatch", and `GITHUB_SHA` is the "Last commit on the
  `GITHUB_REF` branch or tag" (Events that trigger workflows). So a
  dispatch can name a tag as well as a branch. A tag named `main` is a
  case: the branch rule of the environment uses the rule type Branch, and
  the probe dispatches on a tag named `main`. The page does not say which
  copy of the file runs. So the design takes the worst case: a dispatch on
  a job branch or a tag runs the copy of that branch or tag. Only the
  branch rule of the environment keeps the key from that run.
- The token: "The installation access token will expire after 1 hour", and
  its requests "are attributed to the app" (Authenticating as a GitHub App
  installation).

**Each host:**

| Host | Who asks for the merge | Who holds the token of the merge GitHub App |
|---|---|---|
| The owner's PC, the merge command | The merge command. With `mergeCall` `owner-command` or `not-decided` it makes the merge call with the owner's account. After the ruleset, GitHub refuses that call (not measured). With `mergeCall` `merge-workflow` it makes no merge call: on the guard's allow it sends `workflow_dispatch` for the merge workflow on the default branch, with the job, the pull request and the head commit (built, SF-MERGE-WORKFLOW-1). | The merge job only. The PC holds no key and no token of the App. |
| The coordinator in a cloud scheduled task | Nothing. With `mergeCall` `merge-workflow` it gives the step table `owner-command`, so the job waits for the owner's merge command. On 2026-12-15 Anthropic's proxy refused writes outside the allowed git operations (SF-ACTION-BUILDER-SANDBOX-1). A dispatch POST through that proxy is not measured, so the cloud scheduled task never sends one. `coordinator-routine` stays refused (Get-SfCoordinatorMergeCall). | The merge job only. A cloud scheduled task is a model session. |
| The GitHub Actions coordinator | The same dispatch, with `GITHUB_TOKEN`, when `mergeCall` is `merge-workflow` (built, SF-MERGE-WORKFLOW-1). That `GITHUB_TOKEN` has `actions: write` for it (section 14.5). A dispatch made with `GITHUB_TOKEN` starts a run (section 14.5). | The merge job only. The coordinator's own job never references the environment. This replaces the App token in the coordinator's job (SF-ACTIONS-HOST-MERGE-1). |
| The Azure Functions app (not built) | The app. | The app asks Key Vault to sign, and the key stays in Key Vault (Merging, above). No model runs there. |

**What stays open:**

- A worker that runs `gh` as the owner has the owner's admin rights. The
  ruleset writes need the permission Administration, write (Permissions
  required for GitHub Apps). So such a worker can change or delete the
  ruleset before it merges, or change the environment and read the key
  (the first bullet of The decision). The readiness check sees a changed
  ruleset on its next run. It does not see a key that was read and a
  setting that was put back. This is why SF-WORKER-ADMIN-TOKEN-1 comes
  first. The way it takes is The worker's token on the PC, below.
- The Claude GitHub App has Administration, read only (Claude Code GitHub
  Actions, https://code.claude.com/docs/en/github-actions.md). A user access
  token "is further limited by any scopes or permissions granted to the
  token" (Authenticating with a GitHub App on behalf of a user). So a cloud
  worker through that App cannot change a ruleset. That is not measured.
- A private target on GitHub Free has no rules and no environment secrets
  (measured 2026-11-29, section 13; Deployments and environments). There
  the guard stays a rule of the factory. A public target, or GitHub Pro or
  Team, is the owner's decision.
- The settings file does not name the merge GitHub App yet. So the
  readiness check names the App's id, and the owner checks it
  (SF-READY-MERGE-BYPASS-1).
- The sandbox probe is the proof that is left (SF-MERGE-IDENTITY-BYPASS-1,
  What it must prove).

**The merge workflow, as built** (SF-MERGE-WORKFLOW-1, 2026-12-15). The
bootstrap writes `.github/workflows/factory-merge.yml` from the template
`Templates/bootstrap/factory-merge.yml`, with the GitHub Actions
coordinator, because the merge job runs the merge command from the same
module copy in `.factory/module/`:

- It starts on `workflow_dispatch` only, with three required inputs: `job`,
  `pull-request` and `commit`. Its `run-name` holds all three
  (`Factory merge: job <n>, pull request <p>, commit <sha>`), so a part
  finds the run of one ask by its name (`Get-SfMergeRunName`).
- Its `GITHUB_TOKEN` has `contents: read` and nothing else. One concurrency
  group for the repository, with `cancel-in-progress: false` and
  `queue: max`: one merge at a time, and a waiting run is never replaced.
- One job, `merge`, with the environment `factory-merge`, a job condition
  that the ref is the default branch, and a time limit of 15 minutes.
- Its steps, in order: the checkout of `.factory/module/` only, with
  `persist-credentials: false`; the first step, which refuses unless the run
  is on the head of the default branch (`Test-SfMergeJobStart`, with the
  rule `Get-SfMergeJobStartDecision`); the token step
  `actions/create-github-app-token`, pinned by its full commit SHA, for the
  current repository only, with Contents write, Pull requests read, Issues
  write and Actions read; the merge command, `Invoke-SfJobMerge -MergeJob
  -Commit <commit>`.
- The first step reads the default branch and its head with `GITHUB_TOKEN`
  through the boundary reads `Read-SfCoordinatorDefaultBranch` and
  `Read-SfCoordinatorBranchHead`. It refuses an input that is not a whole
  number (job, pull request) or a full commit id, a ref that is not
  `refs/heads/<default branch>` (a job branch, a tag named `main`), and a
  commit that is not the head now (a re-run, or a run that waited while
  main moved). A read that fails is Not known. Each refusal ends the job
  before the token step.
- The inputs reach each script only through environment variables. No
  `${{ }}` is inside a script. No step checks out a job branch. No step
  runs a model.
- In the merge job, the merge command merges only when `mergeCall` is
  `merge-workflow`, and only when the head of the pull request is the
  commit of the dispatch. The guard runs again there.
- The ask, for each part that sends a dispatch (`Get-SfMergeRunAsk`): read
  the runs of the head of the default branch (GET `actions/runs` with
  `head_sha`, every page). A run of the merge workflow for the same job,
  pull request and commit that is not completed: no dispatch. No such run:
  one dispatch, never sent again in that run (section 14.1). A run that
  ended while the job is still at CI: the GitHub Actions coordinator stops
  the step and the job waits for the owner; the owner's merge command sends
  one new dispatch, because the owner's run is the decision.
- The owner's removal of `factory:needs-owner` answers that stop. The
  coordinator reads the events of the job ticket (`Read-SfJobIssueEvents`)
  and the time an owner last removed the label
  (`Get-SfOwnerLabelRemovedTime`, the owner rules of the pause label). An
  owner's own removal counts, whatever came before it. If a removal by a Not
  known author comes after it, or no owner removed the label and such a
  removal is there, the time is Not known, and the step stops
  (SF-CONTROL-LABEL-REMOVAL-1). The decider's series (section 6) and the
  count of the lock notes read the same time. A
  run that ended stops the step only when GitHub made it after that time.
  So the job asks once more, and a new run that ends with no merge stops
  it again. A read of the events that fails is Not known, and the step
  stops.
- A dispatch of the GitHub Actions coordinator with no answer is a wait,
  not a stop: the run line says Not known, and the next run reads the
  runs before it asks again. GitHub's 4xx answer stops the step with
  GitHub's reason. The run line says what the ask did: it waits for an
  open run, it asked, or Not known.
- The owner's merge command reads the runs and the pull request again after
  the dispatch. Only a new run answers the dispatch: a run of the same ask
  whose id was not in the list before. A run that ended before the
  dispatch is never given as its run. A dispatch that GitHub answered with
  HTTP 4xx and that lists no new run is refused, with GitHub's reason. A
  dispatch with no answer and no new run is Not known. A dispatch that
  GitHub took with no new run listed yet says that the new run is Not
  known. The next run reads the runs before it sends.
- The first step takes job and pull-request only from 1 to
  [int]::MaxValue, the range of the merge command's parameters.
- The guard's check that main is green reads only the runs of the CI
  workflow, so the merge job's own run on the head of main does not make
  main red.

The sources (read 2026-12-15): the dispatch takes `ref`, "a branch or tag
name", and at most 25 inputs, and answers 200 with `workflow_run_id`,
`run_url` and `html_url` (GitHub REST, Workflows, Create a workflow dispatch
event). `run-name` "can include expressions and can reference the" `github`
and `inputs` contexts (Workflow syntax). Each permission that a workflow
does not name is `none` (Workflow syntax). The token action
`actions/create-github-app-token` v3.4.0 has the inputs `app-id`
(deprecated, "Use 'client-id' instead."), `private-key`, `owner`,
`repositories` and `permission-<name>`; with no `owner` and no
`repositories`, the token is for the current repository (its `action.yml`
at commit `f418cff399f7aef4c2f0ad47e25ca7a6abbdd6fc`).

Not measured: that a dispatch with `GITHUB_TOKEN` needs `actions: write` (the
REST page read gives no permission for the call); the `head_sha` of a
`workflow_dispatch` run (the design takes it as the head of the ref); the
`display_title` of a run whose `run-name` has inputs; the edit of the
coordinator's status comment by the merge GitHub App; and that Contents,
write with Pull requests, read is enough for the merge call (PUT) with the
token of the merge GitHub App. The sandbox probes of
SF-MERGE-WORKFLOW-1 measure the rest (What it must prove).

**Built** (SF-MERGE-IDENTITY-BYPASS-1): the readiness line Merge identity
(section 13). SF-WORKER-ADMIN-TOKEN-1 added the line Worker admin rights
beside it (The worker's token on the PC, below). SF-MERGE-WORKFLOW-1 built
the merge workflow, the merge command's dispatch, the GitHub Actions
coordinator's dispatch and the `mergeCall` value `merge-workflow` (settings
version 9). Its sandbox probes are not run yet.

### The worker's token on the PC (SF-WORKER-ADMIN-TOKEN-1)

**This part applies only while a PC work type of any role is on**
(SF-BUILDER-HOST-1). On 2026-12-14 the owner set the goal that no worker of
any role runs on the PC by default, and that the PC runs only the app
(design rule 2). A worker then runs on a GitHub-hosted runner, on a
builder-only runner pool of the owner, or in Anthropic's cloud (section 7,
Where builders run by default). None of the three uses the PC's `gh`
sign-in. So the change of the PC's `gh` sign-in below is no longer a step
for every owner. Since 2026-12-16 a new install sets no PC work type on
(section 7, The starter set; SF-WORKTYPE-STARTER-SET-1). A target that an
older bootstrap made can still have PC work types on, and an owner can set
one on. While a PC work type of any role is on, the step below still
applies.

- **Replaced on 2026-12-14.** The decision of 2026-12-11 below made the
  switch of `gh` to a fine-grained token a step before action 14, for every
  owner. The owner withdrew that step. The reason: the sign-in of `gh` is
  for the whole PC (measured 2026-12-11, SF-WORKER-ADMIN-TOKEN-1). So the
  switch changes every other project of the owner on that PC. A normal
  owner must never have to change his own sign-ins.
- The decision of 2026-12-11 stays as the way while a PC work type of any
  role is on. The warning of that work type names it (section 7).
- The readiness line Worker admin rights still reads the sign-in of `gh`
  for every target. That it applies only while a PC work type of any role
  is on is not built (SF-WORKER-ADMIN-PC-ONLY-1).
- The text below is kept as the record of 2026-12-11.

**The problem, measured.** On the owner's PC, `gh` is signed in with an
OAuth token of the owner's account, kept in the Windows keyring, with the
scopes `repo`, `workflow`, `gist` and `read:org` (`gh auth status`,
2026-12-11). Every process of the owner's Windows account can use that
token, also each PC worker. The owner is an admin of the target, so each PC
worker is an admin too (The merge identity, What stays open).

**The decision** (2026-12-11; since 2026-12-14 only while a PC work type of
any role is on, above):

- `gh` on the PC is signed in with a fine-grained personal access token of
  the owner. The owner makes it in the browser and gives it to `gh`. No
  session of Claude reads, prints or types it.
- The token's resource owner is the owner's account. It has "Only select
  repositories": each target, the factory repository and the sandbox
  repositories.
- Its repository permissions: Contents, write; Pull requests, write;
  Issues, write; Actions, write; Workflows, write; Commit statuses, read;
  Metadata, read. It has no Administration, no Environments, no Secrets and
  no Variables permission.
- Actions, write is for the dispatch of the merge workflow
  (SF-MERGE-WORKFLOW-1). Workflows, write lets a builder push a change to a
  workflow file, as the OAuth token does today. A pushed workflow already
  gives a builder `github-actions[bot]` (One identity for each role).
- The owner makes every change to a ruleset, an environment, a secret or a
  GitHub App in the browser. The owner's own Claude Code sessions on the PC
  use the same token, so they cannot make these changes either.
- A worker can still read this token. That is safe only because the token
  has no admin rights. A builder GitHub App on the PC
  (SF-BUILDER-SOURCE-1) does not close this gap alone: while the OAuth
  token stays in the keyring, a worker can use it.
- The token expires. The owner gives it an expiry date and makes a new one
  before that date. After it expires, each read of GitHub fails. A failed
  read is a wait, never a pass (section 14.1).

**The sources** (each read 2026-12-11):

- A token "is further limited by any scopes or permissions granted to the
  token", and it cannot "grant additional access capabilities to a user".
  Each fine-grained token is "limited to access resources owned by a single
  user or organization", and it can be limited to selected repositories.
  The expiry is 1 to 366 days, or none; the default is 30 days. (Managing
  your personal access tokens,
  https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens.)
- The REST interface never returns a secret's value: it "Gets a single
  repository secret without revealing its encrypted value" (REST, GitHub
  Actions secrets). The risk is a change to the environment's branch rule
  and then a workflow run that reads the key, not a REST read.
- The dispatch of a workflow needs Actions, write (Permissions required for
  fine-grained personal access tokens).
- Managing your personal access tokens lists, among the things that a
  fine-grained token cannot do: "Using fine-grained personal access token
  to call the Checks API".

**Measured** (the sandbox probe, 2026-12-11, `gh` signed in with this
token on a private sandbox repository; each permission is GitHub's
`X-Accepted-GitHub-Permissions` header of the answer):

| Call | Answer | Permission it needs |
|---|---|---|
| a new ruleset | 403, "Resource not accessible by personal access token" | Administration, write |
| a new environment (the same call sets its admin bypass) | 403, the same message | Administration, write |
| a change to the repository settings, the Actions settings | 403, the same message | Administration, write |
| the list of secrets, the public key for a secret | 403, the same message | Secrets, read |
| the Actions settings, read | 403, the same message | Administration, read |
| `commits/{sha}/check-runs` | 403, the same message | Checks, read |
| `actions/runs`, and the jobs of a run with the job `CI result` and its conclusion | 200 | Actions, read |
| a commit's combined status | 200 | Commit statuses, read |
| an issue, a comment, a label, a push of a branch, a draft pull request, its close, the delete of the branch | each worked | the permissions of the decision |
| `gh pr checks` | worked | not shown |

- The repository's `permissions` field still says `admin: true` with this
  token. It shows the owner's role, not the token's limit.
- So the read of the Actions settings tells the readiness check the two
  apart: 200 means the account of `gh` has admin rights through its token;
  403 with the message above means it has not.
- The factory read `CI result` with `commits/{sha}/check-runs`, and with
  this token that read fails. So the factory now reads the jobs of the
  workflow runs of the commit, which this token can read
  (SF-CI-RESULT-READ-1; How the factory reads CI result, above). A run with
  this token that reads `CI result` end to end is not measured yet
  (SF-CI-RESULT-READ-SANDBOX-1).
- Not measured: the change of a ruleset or of an environment's branch rule
  on a public repository or with GitHub Pro. Both sandboxes are private on
  GitHub Free, where rulesets are not available. The 403 above names the
  token, and the header names Administration, write, so the token is the
  cause. The dispatch of a workflow: no sandbox workflow has
  `workflow_dispatch`.

**The sandbox probe** (SF-WORKER-ADMIN-TOKEN-1, What it must prove). With
`gh` signed in with this token, on a sandbox repository:

1. Each worker call works: a push of a branch, a comment, a label, a pull
   request, a read of workflow runs, and a dispatch.
2. The reads of `CI result` that the guard and the app make work, or each
   gives a failed read (the last source above).
3. Each admin call is refused: a new ruleset, a change to a ruleset, a
   change to the environment's branch rule, and a change to its admin
   bypass. If GitHub does not refuse one, the probe removes what it made,
   and this decision goes back to the owner.
4. The probe finds a read that tells the readiness check whether the PC's
   account has admin rights through `gh` (Measured, above: the read of the
   Actions settings).

**Built** (SF-WORKER-ADMIN-TOKEN-1, 2026-12-14): the readiness line Worker
admin rights (section 13, The readiness check). It reads the Actions
settings with the account that `gh` uses, and says Passed for the 403 above,
Missing for 200, and Not known for any other answer. While that line is not
Passed, the Passed words of the merge identity say so. The bootstrap's
step for the merge GitHub App, and every readiness line that names that
App, say that action 14 waits for this line.

Not done: the switch of `gh` on the PC to this token. Since 2026-12-14 it
is not a step for every owner (above). While a PC work type of any role is
on, the owner makes it, after SF-CI-RESULT-READ-SANDBOX-1, and is told first that it
changes every session on the PC. The change of a ruleset and of an
environment's branch rule with this token on a public repository is not
measured yet.

**What stays open:**

- A PC worker runs as the owner's Windows account. So it can reach what
  that account can reach on the PC, also the browser where the owner is
  signed in to GitHub as an admin. A worker in its own Windows account, with
  no browser session, closes this (SF-WORKER-OS-ACCOUNT-1). That a worker
  can use the browser's session is not measured. Since 2026-12-14 this
  applies only while a PC work type of any role is on.

### Where a reviewer's rules come from (SF-REVIEWER-RULES-FROM-MAIN-1)

A reviewer and a security reviewer take their rules from the default branch
at one named commit, the rules commit. They never take them from the job
branch. The rules are every file of the repository that Claude Code reads
as instructions, settings or tools. The list below is the set that the
documentation names (read 2026-11-30). It is not a closed list: the
checkout of the rules commit covers every such file, also one that a later
Claude Code version adds.

- the agent definitions (`.claude/agents/`);
- the skills (`.claude/skills/`) and the commands (`.claude/commands/`);
- the rule files: `CLAUDE.md`, `CLAUDE.local.md` and `AGENTS.md` in each
  folder, `CONTRIBUTING.md`, `.claude/rules/`, and each file that they
  import;
- the Claude Code settings (`.claude/settings.json`,
  `.claude/settings.local.json`);
- the project's MCP servers (`.mcp.json`);
- the output styles and workflows (`.claude/output-styles/`,
  `.claude/workflows/`).

The job branch's copies of these files are data under review. A change to
them is a finding to check, never a rule to obey (review finding SR-03).
Why: Claude Code reads these files from the folder it starts in. A builder
writes the job branch, so a builder could write its own reviewer's rules.

Claude Code's documentation, read 2026-11-30, says where it reads each one:

- `CLAUDE.md` and `CLAUDE.local.md` "from your current working directory
  and every directory above it", at launch. One in a folder below loads
  once Claude reads a file in that folder. An `@path` import resolves from
  the file that holds it (code.claude.com/docs/en/memory).
- `.claude/rules/` files with no `paths` field load at launch
  (the same page).
- Project subagents are found "by walking up from the current working
  directory" to the repository root, in each `.claude/agents/`. A folder
  given with `--add-dir` also gives its `.claude/agents/`. The `--agents`
  flag gives agents of a higher priority (code.claude.com/docs/en/sub-agents).
- The project's skills come from `.claude/skills/` in the start folder and
  each folder above it, up to the repository root. A folder given with
  `--add-dir` also gives its skills. In a linked git worktree with no
  `.claude/skills` at its root, Claude Code v2.1.277 or later loads the
  main checkout's skills (code.claude.com/docs/en/skills).
- `.claude/settings.json` and `.claude/settings.local.json` come from the
  session's primary working directory. `--settings` is above them
  (code.claude.com/docs/en/settings).
- `.mcp.json`, `.claude/commands/`, `.claude/output-styles/` and
  `.claude/workflows/` are project files too
  (code.claude.com/docs/en/claude-directory).

So the rules depend on the folder the worker starts in. The rule for the
reviewer's start:

- The coordinator reads the head commit of the default branch when it
  starts a reviewer or a security reviewer. It writes that commit in the
  start record, as `Rules commit: <commit>`. It uses two reads it already
  has: the name of the default branch (as for a new pull request), then the
  head commit of that branch (as for the job branch). If a read fails, or
  the branch has no commit, the coordinator posts no start record. The step stops, and the job waits for the owner,
  as for any action that fails.
- The worker starts Claude Code in a checkout of the rules commit. It reads
  the job branch only through git: `git diff <rules commit>...<start commit>`
  (the diff from their merge base) and `git show <start commit>:<path>`. It
  never checks out the job branch in its start folder, below it, above it,
  or in a folder given with `--add-dir`. The start folder is never a linked
  git worktree whose main checkout holds the job branch.
- The worker checks that the rules commit is on the default branch
  (`git merge-base --is-ancestor <rules commit> origin/<default branch>`).
  A start record that names any other commit gives no review. If main moved
  after the start, the worker still uses the rules commit of its record: that
  commit is on main, and the record names the rules the review used. Whether
  a newer rule on main must restart the review is not decided
  (SF-REVIEWER-RULES-CHECKOUT-1).
- The bootstrap's reviewer agents (section 13) tell the reviewer the same
  rule in words.

What is built: the coordinator writes the rules commit in the start record,
and the agent templates say the rule. A Claude cloud reviewer starts in a
clone of the default branch, and fixed lines of its prompt check out the
rules commit there (How a Claude cloud reviewer works, above). What is not
built: the start script that makes the checkout on the PC (section 7, How a
worker starts, holds the contract). What is to prove: one sandbox run with a
hostile line in the job branch's `CLAUDE.md`
(SF-REVIEWER-RULES-CHECKOUT-1). Whether a reviewer model obeys such a line
is not verified. Copilot code review has the same gap
(SF-COPILOT-REVIEW-SOURCE-1).

### Where it runs: a choice of three hosts

Decided 2026-11-29 from SF-ARCH-REVIEW-1 (the owner can reverse it): the
coordinator host is a choice in the registry, of three. A GitHub Actions
workflow in the target is the third choice, to prove. Section 14.5 holds the
three choices, their locks and the GitHub Actions facts. The text below
describes the cloud scheduled task and the Azure Functions app.

From the Claude Code documentation, checked 2026-11-28
(https://code.claude.com/docs/en/routines.md,
https://code.claude.com/docs/en/cloud-environments.md), and the probes in
`factory-sandbox` on 2026-11-29 (SF-ROUTINE-PROBES-1 holds each measurement):

| Need | Claude Code cloud scheduled tasks | Verdict |
|---|---|---|
| Wake on a label or a pull request | an issue or pull request event starts a run in 7 to 12 seconds; the event names the issue or pull request, not the label | measured: works |
| Wake when CI finishes | no such trigger; the target's last CI job adds a label with its job token, and that label event wakes the cloud scheduled task in about 12 seconds | measured: works |
| Backstop timer | once an hour at most; an hourly run found a labelled issue that no event had reached | measured: works |
| Run the guard | runs the guard code in its own clone | yes |
| GitHub writes | `gh issue create` was refused with "GitHub GraphQL is not available from Claude Code sessions" (first probe, 2026-11-29); the REST interface (`gh api`) wrote issues and comments; a label write from a cloud scheduled task is not measured yet; a new pull request (POST pulls) from a cloud scheduled task is not measured yet (SF-PR-OPEN-ROUTINE-1); the cloud proxy refuses writes to git references (HTTP 403); comments carry the owner's GitHub user, with `performed_via_github_app: claude` | measured, except labels |
| Merge | GitHub merges at a named commit and refuses when the head moved (HTTP 409); but the cloud scheduled task's auto mode safety check refused the merge call before it reached GitHub | measured: blocked by default; the owner's decision (below) |
| Two events at once | each event starts its own run, and runs overlap; in one trial of two runs, a lock made of claim comments let exactly one act | measured once; proven under load in SF-FLOWS-1 |
| Speed | each run clones the repository: about 20 seconds for a small step | measured |
| Limits | 100 runs an hour per account, 30 an hour per cloud scheduled task for API fires; GitHub events have an hourly cap for each cloud scheduled task and each account, and events over it are dropped (cloud scheduled tasks page, read again 2026-11-29); the page gives no value for the caps; every label the coordinator writes is itself an event | measure on the first batch (SF-FLOWS-1) |
| Connectors | a cloud scheduled task made with no connector list gets every connector of the account | measured: the factory makes every cloud scheduled task with none |
| Stability | research preview | may change |

**The lock.** One lock issue for each target (its number is in the settings
file). A run reads job N first, with no lock, and runs the step table on that
read. If the answer is a wait with nothing to write, the run posts no claim
and does nothing more for job N (SF-COORDINATOR-EVENTS-1). Only a run that
acts on job N posts `claim job N token <random>`, waits 10
seconds and reads every page of the lock issue's comments. It counts only
comments the coordinator wrote (the coordinator's account and
`performed_via_github_app`): on a public repository anybody can comment. After
the last `release job N`, the claim with the lowest comment id wins, and every
other run does nothing for job N. The winner reads the job again, decides
again on that read, and runs the step table until it answers "wait", at most a fixed number of steps in
one run, then posts `release job N`. An event that arrives while it holds
the lock is not lost: its run posts a claim and does nothing. After its
release, the winner reads the lock issue again. A claim for job N after the
winner's last read of the job and before its release came from an event the
winner did not read, and the release made that claim count for nothing, so
the winner claims again and runs once more (at most 3 rounds, within the
time limit). A claim after the release is not voided: its own run acts. A
step that fails stops the run, and the job waits for the owner. A read that
fails is different (decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can
reverse it; section 14.1): the job waits for the next run, and it waits for
no owner. When the reads fail for 2 hours, in 3 runs in a row or more, the
app shows the job in Problems (SF-READ-WAIT-1, SF-READ-WAIT-TIME-1).

A claim with no release after a time limit is stale. The limit is longer than
the longest run the coordinator allows itself, and a run stops before it
reaches it. A run takes over a stale claim by posting
`release job N stale <claim id>`, then claims as usual. Before each step, the
winner reads the lock issue again: if a release after its own claim exists,
it stops at once and does nothing more. So a slow winner never acts after a
takeover. Tested code
decides all of this from the comments' first lines (Claude Code adds a
footer to each comment it posts), never a model. Not verified: that GitHub
gives comment ids in creation order and lists every comment after 10 seconds;
the trial agreed, and SF-FLOWS-1 proves it under load. A git reference would
be a cleaner lock, but the cloud proxy refuses that write. SF-COORDINATOR-1
builds the lock.

**A lock read that fails** (SF-LOCK-UNKNOWN-1). A read of the lock issue
that GitHub does not answer, or whose answer is Not known, never means
"held" and never means "not held" (hard rule 13). A run that does not hold
the lock writes nothing to the job. The rules:

- The read after the claim fails: the run does nothing for the job, and
  posts no release. A release voids every claim before it, so it could void
  the claim of a run that holds the lock. That run would stop only at its
  next step, and a third run could act beside it. So the claim of the
  failed run stays until it is stale.
- The read before the release fails: the run posts its release only when
  both are true. Its last lock read that worked said that it held the lock.
  And its claim is younger than half the stale limit (15 minutes) by the
  run's own clock, timed from before it posted the claim. Only a run that
  holds the lock, or a run that takes over a stale claim, posts a release.
  While this run held the lock, no other run held it. A takeover of its
  claim needs a claim older than 30 minutes. So no other run holds the lock,
  and the release voids only claims of runs that did nothing. The job does
  not wait 30 minutes for a stale claim. Otherwise the run posts no release.
  The release rests on the run's clock, as the stale rule does.
- A run that ends with a lock that is Not known, and posts no release,
  posts one lock note: `lock not known job N claim <claim id>`. The lock
  decision reads no note: a note is not a claim and not a release. A run
  that does not hold the lock writes on the lock issue already (its claim).
  A note changes no job, and a run for the lock issue does nothing. If the
  note cannot be posted, the run says so, and the count misses that run.
- A note comes from three kinds of run. A run could not read the lock issue.
  A run read the lock issue, and the lock was Not known (its claim was not
  listed, or a lock comment had no id). A run did steps, and then could not
  post its release (its read before the release failed, and the rule above
  did not let it post the release). So a note does not show that the job
  did not move.
- The count for job N is the coordinator's notes for job N after the last
  `release job N` with no `stale` word. A takeover's release does not start
  the count again: it does not show that the job moved.
- A run that holds the lock and counts 3 or more notes reads the issue
  events of the job ticket. It then counts only the notes that GitHub made
  after an owner last removed `factory:needs-owner` from the job ticket: the
  owner's answer. This is the rule of the merge workflow ask
  (`Get-SfOwnerLabelRemovedTime`). A removal through a GitHub App is not
  the owner's answer. Why: a run can stop after its wait for the owner and
  before its release, or write the label and not the status. Then the notes
  stay after the last release. Without this rule, the owner's answer would
  not end the wait: the next run would stop the job again on the same notes
  (review finding 1 of SF-LOCK-UNKNOWN-1).
- If that count is still 3 or more, the job waits for the owner. The run
  does no other step for the job. The reason is "Lock: Not known. The lock
  issue #<n> has <count> lock notes for this job after its last release and
  after the last answer of the owner. If the lock is Not known at the end of
  a coordinator run, and the run posts no release, the run posts a lock
  note." Then the run posts its release, and the count starts again. If the
  run cannot write the wait for the owner, it posts no release: the count
  stays, and the next run that holds the lock tries again.
- If the issue events cannot be read, the owner's answer is Not known. The
  job waits for the owner, with the count after the last release. The
  reason says "after its last release" only, and adds "Not known: the
  coordinator could not read the issue events of the job ticket. It could
  not see the last answer of the owner."
- One note reports nothing to the owner. The next run tries again.
- While every lock read fails, no run can read the notes, so no run can
  count them. The first run that holds the lock again counts them. A lock
  issue that no run can read stops every job with no word to the owner
  (SF-LOCK-UNREADABLE-1).

A run for job N holds the lock while it writes the wait for the owner, so
two runs never both write to the job. The count lives on the lock issue, on
GitHub, never in a run (design rule 4).

**The label repair** (SF-LABEL-REPAIR-PARTIAL-1, decided 2026-12-24;
`Set-SfCoordinatorLabels`, `Get-SfLabelRepair`). Two steps remove two labels,
the state and the round: Review to Building after a FIX FIRST, and CI to
Building after a test record. A run can stop after each call. The rules:

- **The order.** The new labels come first, in one call. Then the old labels
  go, and the state label goes last. So the job has two state labels until
  the last call, and one half-done state covers each stop. The label writer
  holds this order, so each caller has it, also the repair itself.
- **The proof.** The step writes the status comment after the labels. So the
  status comment still shows the state and the round that the step started
  from. The repair acts only when the step table moves that state to the new
  state label. With no status comment, no step ended, and that state is
  To sort when that label is there, else Ready. A status comment that still
  shows To sort for a job with no To sort label counts as Ready: the owner
  set the state, or a run stopped before the status (SF-INTAKE-READY-1).
- **The state.** The job has the old and the new state label: the old one
  goes. A move to Merged is never repaired this way.
- **The round.** The old round label goes only when all of these are true:
  the step takes the next round (Review or CI to Building), the job has
  exactly two round labels, and they are the round of the status comment and
  the round after it. The repair removes the lower one. So a repair never
  lowers a round, and it never gives a round after round 3.
- **The label rules come first** (section 4, The labels of a job ticket that
  gate a step; SF-OWNER-LABEL-RULE-1). The proof above reads names. The label
  rules read who set each round label. The repair removes the old round label
  only when the rules find no change of another account, know every part of
  the answer, and say that the higher round counted last. If they refuse a
  change, both round labels stay and the job waits for the owner. If they are
  Not known, the run counts a failed read and removes no label. But if the job
  already waits for the owner, or another account removed that wait or changed
  the work type, the job waits for the owner at once. Then the run counts no
  failed read. It removes only the old state label, and keeps both round
  labels. If an owner
  set the lower round last, the repair does not take it away.
  The repair never removes `factory:needs-owner`.
- **A stop from an older version.** Before 2026-12-24 the state label went
  first. Such a stop leaves one state label, Building, and two round labels.
  The same proof repairs it. If the job already waits for the owner, the
  repair keeps `factory:needs-owner`. The owner removes only that label. But
  if the status comment says that a change of the round label does not count,
  the owner does the steps that it gives.
- **All else waits for the owner:** two round labels that this proof does not
  explain, three round labels, or a status comment that the coordinator
  cannot read.

A second round label that another account adds after CI goes back to Building
in the same round has the names of a stopped step. The event of the label
tells them apart. The label rules refuse it, and the job waits for the owner
with both labels. The job loses no round.

**One job that throws** (SF-RUN-JOB-ISOLATION-1). An error that no step
expects (a defect, or a document that the code cannot take) stops one job. It
never ends the run for the jobs after it. The rules:

- An error in a step stops the job as a failed step does. The job waits for
  the owner, and the status comment gives the reason. Then the run posts its
  release and goes on to the next job.
- The stop itself can throw: it reads the job and runs the step table again,
  so the same error can come again. Then the run writes one thing more for
  the job, the label `factory:needs-owner`. It writes no status comment,
  because the read that names the status comment did not work. When the job
  ticket has no status comment, the app says that the job waits for the
  owner and that the reason is Not known. The run's line has both errors.
  The hourly run then leaves the job alone, so the same error does not come
  back each hour with no word to the owner.
- Before that one label, the run reads the job ticket again. A closed job
  ticket does not get the label (section 7, The event of a closed job
  ticket). If this read fails too, the run adds the label: an open job must
  not lose its wait for the owner, and more waiting is always safe. The cost
  is one wrong label on a closed job ticket, which moves nothing.
- The run's line says that the job waits for the owner only when the owner
  label is on the job ticket: the run wrote it, or a read after a stop that
  failed shows it. If not, the line says that the coordinator could not make
  the job wait for the owner. This holds for each stop: after a failed step,
  at the step limit and for the lock notes.
- A lock read whose answer the code cannot take is Not known, as a lock read
  that GitHub does not answer (above).
- An error while a run reads whether the lock notes reach the owner also
  makes the job wait for the owner. That wait follows the rule of the lock
  notes: if the run cannot write all of it, or its stop throws, the run posts
  no release. So the count of the notes stays, and the claim is stale after
  the time limit.
- The run also has one catch around each whole job, for an error in no rule
  above. It writes nothing on GitHub: at that place the run does not know
  whether it holds the lock. A claim that stays is stale after the time
  limit. The run's line keeps what the rounds before the error did, and says
  Not known. The run goes on to the next job.
- The run's line names an error by its type, and by the file and the line of
  the code. It never holds the message of the error: a message can hold text
  from a job ticket, which any account can write on a public repository. The
  status comment holds only the fixed sentence of the step.

**The coordinator run** (SF-COORDINATOR-1, `Invoke-SfCoordinatorRun`). The
cloud scheduled task's prompt is fixed (`src/routines/coordinator.prompt.md`): it runs
this one entry point with the target and the issue number of the event, or
none for the hourly run, and reports its one line. The "Default" cloud
environment has no `pwsh` (measured 2026-11-29). So the prompt downloads one
pinned PowerShell file, checks its SHA256 hash, and stops if either fails
(SF-ROUTINE-PWSH-1, `src/routines/README.md`). The run:

- reads the settings file and the registry from the default branch. With no
  lock issue or no coordinator source it takes no lock and writes nothing;
- takes the comment lock above with `-Lock comments` (the default, for the
  cloud scheduled task). With `-Lock none` it takes no lock and needs no lock issue: the
  GitHub Actions host lets one run go at a time. Each choice does nothing
  when the registry names another host, or when the registry cannot be read
  (section 14.5);
- steps the job the event names, when the issue is open. The lock issue and
  the control issue are never job tickets. An event of the control issue
  steps every open job when the pause is off (section 14.2);
- steps, for an event on a pull request, only the job of that pull request
  (SF-COORDINATOR-EVENTS-1). The head branch `factory/job-<n>` names job n.
  A pull request on another branch names each job that a `Closes #<n>` line
  of its text names. Each named job must be an open job ticket. A pull
  request that names no job steps nothing. The pull request only wakes the
  run: the run reads each job fresh, so a pull request from any account can
  only start a run that finds nothing to do. Any account can write the text,
  so a number outside 1 to 9999999999 is left out, and the run reads at most
  10 `Closes` issues; it says so when it leaves the rest;
- does intake first, in the hourly run: one job ticket for each OPEN item
  file with none (section 4, How intake makes a job ticket; SF-INTAKE-1).
  Its line ends the run's summary;
- steps, in the hourly run, every open job ticket at To sort, Ready,
  Building, Review or CI, or with state labels the step table cannot read.
  A job that waits for the owner is never picked, and nor is a job at
  Merged or Stopped. A job with a read wait (section 14.1) has no label of
  its own, so the run steps it. To sort is in the list since SF-INTAKE-HOURLY-1: a job
  ticket that no event reaches gets its job facts all the same. Two causes
  are known. Intake writes with `GITHUB_TOKEN` on the GitHub Actions host,
  and that write starts no run (section 14.5). An event over the hourly cap
  is dropped (section 5, Where it runs). The run reads the open issues after
  intake, so it steps at To sort a job ticket that intake made in this run,
  when GitHub lists it. It steps one job at a time, each under its own lock.
  A job at To sort that only waits for the decider gets a read and no
  claim. It still counts in the list below. The list is in
  issue order, and the run starts at a place that moves with the hour: the
  hour number since 1970 (UTC), times 10, modulo the count of jobs. The run
  goes round the list from that place until the list ends or the time
  limit comes. If the count of jobs does not change and every hourly run
  reaches at least 10 jobs, every job is reached within (count of jobs /
  10, rounded up) hourly runs in a row. If the count changes between runs,
  the places move, and there is no bound today: a job can wait many hourly
  runs. A run that reaches fewer than 10 jobs says so in its line, and the
  bound does not hold for the jobs it left either (SF-SWEEP-SHORT-RUN-1
  holds both cases);
- reads each job before it claims the lock (the lock, above), and claims
  only when the step table gives an action. With `-Lock none` there is no
  claim, so the run reads the job only once before each step. The read
  before the claim comes right after the event, with no 10 second wait. If
  GitHub lists a new comment late, the read can show the job before the
  event's change and give a wait: that event then starts nothing, and the
  next event or the hourly run steps the job. The job is slower, not stuck;
- uses fixed limits: a 10 second wait after a claim, no step after 7
  minutes (cloud commands stop at 10 minutes, section 7), a claim stale
  after 30 minutes, and 5 steps for one job in one run. A run that reaches
  5 steps makes the job wait for the owner;
- reads the job fresh before each step, and asks the lock again. A read that
  does not list every comment this run posted on the job ticket, or every
  pull request this run opened for the job, is Not known: the run stops and
  does nothing on it;
- does no more steps for a job in this run after a step that started a
  worker; the next run reads the worker;
- writes a label change as one call that adds, then one call for each label
  that it removes, because GitHub has no single call that does all of it
  without replacing every label. If a run stops between two calls, the next
  run repairs the labels (The label repair, above). The start labels that no
  worker needs go before the first add (section 7, When the start label comes
  off);
- makes a job wait for the owner when a step fails, with the reason
  ("The coordinator could not change the labels. The step stopped.");
- goes on to the next job when one job throws (One job that throws, above).

**How the coordinator reads a job** (SF-STEP-INPUT-1,
`Read-SfCoordinatorJob`). Each read is a GET through the boundary, and
every list is read to its last page. A read that GitHub does not answer is a
failed read (section 14.1). A document that the reader cannot read makes the
job wait for the owner at once.

- The job ticket and every comment on it.
- The branch `factory/job-<n>`: its head commit, or no commit.
- The workers. A worker is a start record from a coordinator source. It
  runs until an end record with its kind, its round and its commit comes
  after it. Then it is finished or failed, as the end record says. An end
  record with no start record before it counts for nothing. A reviewer or a
  security reviewer is also finished when its verdict record (below) is on
  its start commit: the verdict is its last word. Without that rule, a
  review that asks for a fix would leave a reviewer that runs, and the step
  table never starts a builder while a worker runs.
- The time limit of each worker that still runs: a worker past the limit of
  its work type reads as failed (section 5, A worker past its time limit;
  SF-WORKER-TIME-LIMIT-1).
- Whose end record counts: a reviewer's or a security reviewer's comes from
  a trusted source of that kind in the settings file. A builder's comes from
  an account in `owners`, with or without a GitHub App. The settings file
  has no builder source, so a Copilot cloud agent's own end record does
  not count yet (SF-BUILDER-SOURCE-1). Any other comment with the line
  counts for nothing: on a public repository anybody can comment.
- An end record that was edited after it was made is Not known, as an
  edited verdict record is. The job waits for the owner.
- The review verdicts come from the record comments that the merge proof
  reads (How the coordinator builds the merge proof, below): one reader,
  `Get-SfJobRecord`, the same trusted sources and the same rules. The words
  map to the step table's words by a fixed rule: a review `SHIP` is ship, a
  security pass `CLEAN` is pass, and `FIX FIRST` is fix for both. Any other
  word gives no one answer, and the job waits for the owner.
- At Review, at CI, and at Merged while the status comment does not show the
  merge, the pull request of the branch: the pull requests from
  `factory/job-<n>` to the default branch, open or not. One open pull
  request is the job's. Two open pull requests are Not known. An open pull
  request from `factory/job-<n>` to another base is Not known
  (SF-COORDINATOR-2 review). With none open, the newest merged one counts,
  then the newest closed one.
- If the branch has no commit and the pull request is open or merged, the
  branch head is the pull request's head commit. A merged job whose branch
  was deleted does not read as "no commit".
- With a head commit, every job named `CI result` of the workflow runs of
  that commit (How the factory reads CI result, section 5). The guard still
  checks the CI workflow at the merge.
- At CI, with an open pull request: main merged in. It is true when GitHub's
  compare of main's head commit and the head commit gives main's head as the
  merge base, the rule the guard uses.
- At Building and at Review, with a head commit: the changed files of the
  branch (The branch risk step, below). A read that
  GitHub does not answer is a failed read.
- At Ready with no work type label: the item file that the job ticket's text
  names, read from the default branch, and the running jobs of each builder
  (section 7, How the coordinator routes a job). A read of the item file that
  GitHub does not answer is a failed read; an item file that is not on the
  default branch is Not known.
- At Ready with a work type label: the same item file, only when the type of
  the label leaves a need of the job open (section 7, The check of the work
  type label).
- The settings file and the registry come from the run (section 5, The
  coordinator run): the trusted sources, the owners, the merge call, the
  risky paths and the builder room.
- At To sort, Ready, Building, Review and CI: every issue event of the job
  ticket, for the labels that gate a step (section 4). Not read while the
  label `factory:needs-owner` is on and the status comment shows the wait. A
  read that GitHub does not answer is a failed read.
- Not in this read: the scripts of a work type. The coordinator reads them
  only when the step table would start a worker, on its lock (The scripts
  check before a worker start, above).

Why not the status script of a work type (section 7): a PC builder's status
script runs on the owner's PC, and a coordinator in the cloud cannot run it.
The end record is on GitHub, where the coordinator reads the state of every
job (CLAUDE.md hard rule 3). Section 7 (How a worker starts) says what runs
the scripts in each place.

So the coordinator routes a job at Ready with no work type label (section 7),
moves a job from Ready to Building, from Building to
Review when the builder's end record says finished, and from Review to CI
when the review says SHIP. With no pull request, it opens one (below). On the
GitHub Actions host the session of the last reviewer opens it, and the job
waits for that (section 14.5). If the
pull request of the branch is merged or closed, a job at Review with a SHIP
waits for the owner with that state, and stays at Review. At CI with a
passed `CI result`, the coordinator asks the guard (below) and makes no merge
call. The merge proof and the app snapshot still read a job with their own
reads (SF-JOB-READER-1).

**How the coordinator asks the guard** (SF-COORDINATOR-GUARD-1,
`Resolve-SfCoordinatorGuardStep`, `Get-SfCoordinatorGuardDecision`). The step
table asks for the guard at CI when `CI result` passed on the head, main is
merged in, the review said SHIP on the head, and it has no guard decision for
the head commit.

- The coordinator builds the merge proof with the merge proof writer
  (`Get-SfMergeProofJson`: How the coordinator builds the merge proof,
  above), for the job's pull request and the job ticket. There is no second
  proof builder. The pull request is the one the job read chose, from
  `factory/job-<n>`, so the labels and the records in the proof are those of
  the job ticket that the pull request belongs to.
- It gives the proof to the guard as JSON (`Test-SfMergeAllowed`), and runs
  the step table again with the guard's decision. The guard is not changed:
  each refusal is the guard's own.
- The decision counts only in the same run. It is not stored: each run asks
  the guard again, and never reuses an earlier decision.
- If the guard's head commit is not the head commit of the job read, the
  decision is stale, and it moves nothing. The coordinator reads the branch
  again (SF-GUARD-STALE-LOOP-1):
  - The branch shows another commit now: the head moved while the coordinator
    built the proof. The coordinator writes nothing for the job, and the next
    run decides again. A push starts CI on the new head, and its `CI result`
    wakes the next run.
  - The branch still shows the commit of the job read, or no commit: the
    branch and the pull request do not give the same head. The run counts
    this (A stale head that stays, below).
  - The branch could not be read: the coordinator writes nothing for the job.
    If that read keeps failing, the job read fails too, and section 14.1
    counts it.
- The coordinator asks the guard before it claims the lock too. The guard
  only reads, so the read before the claim can ask it. A job whose status
  comment already shows the guard's answer gets no lock comment in each
  hourly run. After a claim, the coordinator asks the guard again on its
  fresh read.
- The status comment records the decision as the reason. A refusal is "The
  guard refused the merge." and the text of each reason of the guard, in its
  order. A reason that is Not known stays Not known. The reason field holds
  at most 1000 characters: when the texts do not fit, the status comment
  keeps the whole reasons that fit, then says how many more the guard gave.
  So a reason of the guard that lists places of any count has its own limit:
  it gives the whole first ones, then how many more there are, and it never
  cuts one (`Join-SfGuardPart`, SF-CI-RESULT-STEP-1). The version in a reason
  has no limit yet (SF-GUARD-REASON-LENGTH-1).
  Before that cut, the Not known reasons go first, then the other reasons
  that need the owner (The guard's answer, above), then the rest: the owner
  must read the reason that makes the job wait for the owner.
- The question has a cost. The merge proof is 20 GitHub reads with one
  workflow file, and 2 more for each workflow file more. The files that the CI
  workflow calls can add 121 reads at most (Merging, above). A job at CI with a
  passed `CI result` and a SHIP takes it in every run that reads the job,
  even when nothing changed, and twice in a run that writes. Nothing in the
  status comment proves that the proof is the same as before: the pause, the
  release stop, the CI result on main and the records can each change with
  no new commit. The time of one read from a cloud scheduled task is not
  measured, so the hourly run's 10 jobs are not sure to fit its time limit
  (SF-GUARD-READ-COST-1).
- A refusal with a Not known check makes the job wait for the owner. A
  refusal of checks the guard read makes the job wait at CI when each of its
  reasons clears by itself, and wait for the owner when one reason needs the
  owner (The guard's answer, above: Which refusals clear by themselves).
- On an allow, the job stays at CI, and the coordinator makes no merge call,
  whatever the settings say:
  - `mergeCall` `owner-command` or `not-decided`: the job waits at CI with no
    `factory:needs-owner` label. The guard refuses any job with that label,
    so the label would make the merge command refuse. The reason names the
    commit the guard allowed and the exact merge command:
    `tools/Merge-SfJob.ps1 -Repository <owner>/<name> -Job <n> -PullRequest <p>`.
    The step also writes `ownerMerge` in the status comment, and the
    coordinator adds the label `ready-to-merge` (section 4). The app's Your
    actions shows the job with this command (section 11;
    SF-READY-TO-MERGE-1).
  - `mergeCall` `azure-functions`: the job waits at CI for the merge call of
    the Azure Functions app.
  - `mergeCall` `coordinator-routine`: the job waits for the owner. The
    coordinator does not make the merge call: a cloud scheduled task's auto
    mode safety check refused it (SF-ROUTINE-PROBES-1, probe 3), and the
    coordinator's trusted identity is shared with other cloud scheduled tasks
    until SF-COORDINATOR-SOURCE-1 and SF-VERDICT-SOURCE-1 close. The reason
    tells the owner to set `mergeCall` to `owner-command`.
  - `mergeCall` `merge-workflow` (settings version 9; SF-MERGE-WORKFLOW-1):
    on the GitHub Actions coordinator (`-Lock none`) the step table gives
    `ask-merge-run`. The job stays at CI with no `factory:needs-owner`
    label, and the coordinator asks the merge workflow for the merge call by
    the ask of The merge identity, above. After the ask, the run does no
    more steps for the job. A merge run that ended while the job is at CI
    stops the step, and the job waits for the owner. On a cloud scheduled
    task (`-Lock comments`) the value gives `owner-command`: the owner's
    merge command sends the dispatch. The pause stops the ask, as it stops
    a worker start.
- No code path in the coordinator makes a PUT. The merge action of the step
  table still throws in the coordinator, and only the merge command calls
  `Invoke-SfGitHubMergeCall`.

**A stale head that stays** (SF-GUARD-STALE-LOOP-1, decided 2026-12-24; the
owner can reverse it; `Private/steps/StaleHead.ps1`). If GitHub keeps giving
the merge proof another head than the branch, each decision of the guard is
stale. Without a count, the job would write nothing in each run and never
reach the owner. Nobody has measured such a lag.

- The coordinator reads the branch again after a stale decision. Only a branch
  that did not move counts. So a push between the two reads makes no count and
  no wait, and the run writes nothing. It takes an old count away, if one is
  there (below).
- The count lives in the status comment, never in a session (design rule 4).
  `staleHead` (schema `job-status`, from version 5) holds the two commits, the
  runs in a row with them, from 1 to 3, and the time of the first run.
- The first run with a stale head that stays writes the count: a run that
  writes nothing leaves nothing on GitHub that a later run could count. The
  time of the `CI result` is on GitHub too, but it does not say how long the
  two heads differ.
- The limit is the limit of the failed reads (section 14.1): 2 hours since the
  first run, and 3 runs in a row or more. So a burst of events does not make
  the job wait for the owner. `Get-SfRunCount` holds the rule for both counts.
- Another pair of commits is not the same stale head: the count and the time
  start again.
- Every other status write of a run whose reads all work sets `staleHead` to
  null. So the next stale head starts at 1.
- A run whose reads all work, and that finds no stale head, leaves no old
  count, also when its step writes no status (`Get-SfReadCountReset`, section
  14.1). Examples are a head commit that moved, a title with no item ID, a
  stop of such a job, and a question to the decider that GitHub did not
  confirm.
  Else a later stale head would continue the old count, and its reason would
  give a time from before the good run.
- One count stays there: the one of a wait for the owner that the status
  comment shows. No run asks the guard during that wait, so nothing is known
  about the two heads. The reason of the wait stays correct with its count. The
  count also stays when another account removed the label and the label rules
  set it again.
- The count and that reason go together when the wait ends or gets another
  reason (section 14.1). Examples are a push or a title with no item ID after
  the owner removed the label, a stop of the job, and Merged or Stopped with the
  label off. The title, Merged and Stopped do not check who took the label off
  (SF-OWNER-WAIT-ENDED-BY-1).
- If the schema refuses the new status document, the reason goes on the status
  comment as it was (section 14.1). Past the limit, the two commits and their
  count go there. Under the limit, the job waits for another reason, so the
  count goes.
- A run with a failed read proves nothing about the two heads: it keeps
  `staleHead` as it was, also beside the read wait mark. The second read of
  the branch is such a read: if it fails, the run takes no count away.
- The two counts are apart. A run that counts a stale head read all of the job,
  so it writes `failedReadRuns` 0. The mark of a read wait and a stale head
  never make each other's wait.
- The end of a read wait (section 14.1) writes `staleHead` null too, because
  all reads of that run work, and because such a wait can last for days. So a
  stale head after it starts at 1.
- With `factory:needs-owner` on the job ticket and no wait in the status
  comment, a run for an event of the job counts too. The hourly run looks at
  no job with that label. The label is there before the count reaches its
  limit, so the two commits are not its reason. Until the limit, the status
  comment has the general sentence "The job waits for the owner." and
  `needsOwner` false. At the limit it gets the reason with the two commits and
  `needsOwner` true (SF-OWNER-WAIT-REASON-1).
- Under the limit, the status comment is the only write, and the job stays at
  CI. The reason names the two commits.
- Past the limit, the reason also says what the owner does. If the second read
  shows no branch, the branch can never show the commit of the pull request.
  Then the owner restores the branch at the head commit of the job, or closes
  the job ticket to stop the job.
- Past the limit, the run writes the status comment with the owner flag, then
  adds `factory:needs-owner`. The status comes first, so a stop between the
  two writes keeps the reason: the next run finds the same two commits and
  adds the label.
- If the label write fails, the run writes nothing more for the job, and the
  next run tries again. If the status write fails, the step stops, and the job
  waits for the owner, as for each other step.
- The coordinator does not end this wait: the owner removes the label. If the
  two commits still differ then, the next run makes the job wait again. If
  another account removed the label, the label rules set it again with the same
  reason (section 4; SF-OWNER-LABEL-RULE-1).
- A run counts a job one time, also in a second round (section 5, the lock).
- The read before the claim finds a stale head too. If the run must write, it
  claims the lock, and it asks again on its fresh read. If the status comment
  shows the same count and reason already, the run posts no claim.
- The guard is not changed. No count opens the guard, and no merge call comes
  from a stale decision.
- This rule is for the head in the guard's decision only. The job read also
  takes a head from the list of pull requests. If that head is not the head of
  the branch, the job waits for the owner at once, also after a push between
  the two reads (SF-PULL-HEAD-LIST-1, open).

**How the coordinator opens the pull request** (SF-COORDINATOR-2,
`Invoke-SfCoordinatorAction`, `New-SfCoordinatorPullRequest`). When the
session of the last reviewer opened it already (section 14.5, Who opens the
job's pull request), the coordinator opens none. On the GitHub Actions
host the coordinator never opens one. On another host, the step
table asks for it at Review with a SHIP on the head, and at CI, when the
fresh read of the job found no pull request of the branch. The step writes
the CI label first, then opens the pull request, then writes the status
comment. The job then waits at CI for the `CI result`.

- One POST to `repos/<owner>/<repo>/pulls`: head `factory/job-<n>`, base the
  default branch (read fresh from GitHub), a title, and a fixed text. The
  title is the job ticket's title as one line: control characters and line
  breaks become spaces, and it is cut to 200 characters (the factory's own
  limit). The text is a `Closes #<n>` line, one line that says who opened the
  pull request, and one line that says not to merge it by hand. It holds no
  text from the job ticket and no line that reads as a record (no verdict,
  worker, lock or status line, no HTML comment).
- The POST is never retried (section 14.1). An error after it can come
  after GitHub opened the pull request. So the coordinator reads the list of
  the branch's pull requests again, and never posts a second time in that
  run. An open pull request in that list counts as opened. If none is open:
  - after a 4xx answer (a refusal), the job waits for the owner ("The
    coordinator could not open the pull request.");
  - after no answer, a 5xx or an answer with no number, GitHub may list the
    pull request late, so it is Not known, and the job waits for the owner.
  A list read that fails is Not known too. The next run reads the list
  before it acts.
- An open pull request from `factory/job-<n>` to a branch that is not the
  default is Not known: the job waits for the owner, and no second pull
  request opens beside it.
- A job ticket at CI opens its pull request with no check of a SHIP: the
  step table trusts the CI label, which only the coordinator sets in normal
  work. A person who sets `factory:ci` by hand gets a pull request; the
  guard still checks the review before any merge.
- A pull request of the branch that is merged or closed is never reopened,
  and no new one opens beside it: the job waits for the owner with that
  state. The owner decides: reopen it, or close the job.
- GitHub refuses a second open pull request from one head branch to one
  base. Measured 2026-11-29 in `factory-sandbox` (pull request 43): the
  second POST got HTTP 422, "A pull request already exists", and the
  boundary made 1 call. The first list read right after the POST listed the
  new pull request. A later run that does not see the pull request yet
  therefore cannot open a second one.
- Inside one run, a read that does not list a pull request this run opened
  is Not known (The coordinator run, above).
- The pull request opens ready for review, never as a draft. A draft for a
  reviewer that reads only a pull request is SF-STEP-DRAFT-PR-1.
- Not measured: that the cloud scheduled task's proxy lets this POST through
  (SF-PR-OPEN-ROUTINE-1).

**Who makes the merge call.** A cloud scheduled task cannot, with default settings: its auto
mode safety check refused the call. Changing a Claude safety setting is the
owner's decision (docs/owner-actions.md). Whoever makes the call, the merge
path is the same: the guard runs again on the pull request's head at that
moment, and the merge call carries the commit id the guard allowed, so GitHub
refuses it if anyone pushed after the check. A job the guard allows stays at
`factory:ci`, and its status comment names the merge command and the commit
the guard allowed (How the coordinator asks the guard, above). The ways the
owner can choose:

- allow the one merge call in the coordinator cloud scheduled task's settings, so the
  cloud scheduled task makes it. Measured 2026-11-29: a narrow `permissions.allow` rule in
  the target's `.claude/settings.json` did not stop the refusal, and claude.ai
  has no documented control for it, so this way does not work today;
- the Azure Functions app makes it with the factory's GitHub App;
- the merge workflow makes it with the merge GitHub App, when the owner's
  merge command or the GitHub Actions coordinator asks for it (`mergeCall`
  `merge-workflow`; The merge identity, above; built, SF-MERGE-WORKFLOW-1,
  and its sandbox probes are not run yet);
- the owner runs the factory's merge command on a PC, which runs the guard
  and merges at the commit it names (SF-MERGE-COMMAND-1, below; GitHub's
  merge button names no commit, so it is not one of the ways).

Probes 1, 2, 4b and 5 passed; probe 3 failed at the merge call; probe 6
(limits) is measured on the first batch. By the rule above, the coordinator
is not settled until the owner decides how the merge call is made. If any
probe fails for good, the coordinator is an Azure Functions app (Flex
Consumption) in its own resource group:
GitHub webhooks for every label, pull request and finished CI run, a timer, and
merging with the GitHub App. The region is a setting. In the owner's current
region (westus3), the on-demand rate is $0.000037 per GB-second (Azure retail
price list, 2026-11-28): about $2.50 to $10 a month, before storage and Key
Vault. It needs the owner's go. Scripts deploy it from a PC the owner chooses.

**The merge command** (SF-MERGE-COMMAND-1). The owner runs
`tools/Merge-SfJob.ps1 -Repository <owner>/<name> -Job <issue> -PullRequest <number>`
on a PC. The run is the owner's decision, so nothing asks a question.

- It merges only when `mergeCall` in main's settings is `owner-command` or
  `not-decided`. When the coordinator cloud scheduled task or the Azure Functions app
  makes the merge call, it refuses: two parts would merge one job.
- When `mergeCall` is `merge-workflow` (SF-MERGE-WORKFLOW-1), it makes no
  merge call and writes no label and no status comment. On the guard's
  allow it asks the merge workflow, by the ask of The merge identity,
  above: no second dispatch while a run for the same job, pull request and
  commit waits or runs. The outcome is `dispatched` or `running`, and
  `tools/Merge-SfJob.ps1` ends with exit 0 for both. The merge job runs the
  same command with `-MergeJob -Commit <commit>`: it merges only when
  `mergeCall` is `merge-workflow` and the head of the pull request is that
  commit.
- It refuses unless the pull request's head branch is `factory/job-<Job>`
  and the head repository is the target itself, not a fork
  (SF-READY-PROOF-1). The job ticket and the pull request then belong
  together, so it writes the labels of the right job. It reads `head.ref`,
  `head.repo.full_name` and `base.repo.full_name` of the pull request
  (GitHub REST "Get a pull request", read 2026-11-29). An answer with no head
  repository is Not known.
- Before the merge call, it prints each proof: the review, the security
  pass, the layer-2 scan record, the test record and the CI result. When
  the test record check is off, it prints that. When the changed paths need
  no test record, it prints that. It prints the base commit of a test
  record. For each record it prints
  the account and the GitHub App of the comment, and its link. For the CI
  result it prints that GitHub Actions ran the `CI result` job, and the link
  of the run (a job has no account). When a record's account is one that a
  builder, the coordinator or the decider can also use
  (`Get-SfOtherRoleLogin`), it adds one line that says so. These lines change no refusal of the guard.
- It reads the job fresh from GitHub with the merge proof reads, and runs the
  guard on the pull request's head. The job ticket must be at CI.
- On the guard's allow, it makes the merge call with that commit id. If a
  commit came after the check, GitHub refuses (HTTP 409) and nothing changes.
  On a refusal of the guard, it prints each reason and merges nothing.
- After the merge call, it removes each start label (section 7, When the
  start label comes off) and `ready-to-merge` (section 4). A removal that
  fails stops nothing. Then it adds `factory:merged`, then removes `factory:ci`,
  then writes the coordinator's status comment, in that order. Everything it
  writes after the merge is built before the merge call: if the status
  comment cannot be built, it does not merge.
- It writes the labels and the status comment with the coordinator's own
  writers, `Set-SfCoordinatorLabels` and `Set-SfCoordinatorStatusComment`
  (SF-MERGE-COMMAND-WRITERS-1). A fix to a writer, such as a retry or a new
  status code, then reaches both parts. The pause and resume of
  `Start-SfApp` (section 11) use the same label writer. A test fails when a
  file in `src/SoftwareFactory/` other than `CoordinatorGitHub.ps1` edits a
  comment, removes a label or adds a label to an issue.
- It edits the status comment in place. Measured 2026-11-29 in
  `factory-sandbox` (SF-MERGE-COMMAND-EDIT-PROBE-1): after an edit from the
  owner's PC, a cloud scheduled task's comment keeps its login and
  `performed_via_github_app: claude`, so it is still the coordinator's.
- Measured 2026-11-29 in `factory-sandbox` (SF-MERGE-COMMAND-1): it merged a
  job at the commit the guard allowed, and refused a job after a later push,
  through the guard's run at merge time. The HTTP 409 path through the tool
  is to measure (SF-MERGE-COMMAND-409-1).
- If the job ticket has no status comment from the coordinator, it writes
  none: the app reads only the coordinator's, and the coordinator's
  record-merge step writes it on its next run.
- It is safe to run again. A run that finds the pull request merged makes no
  merge call. It finishes the labels and the status comment only when the
  head commit has a SHIP review and a passed `CI result`.
- A merge call with no answer from GitHub is Not known: the merge can have
  happened, so the next run reads the pull request before it acts.
- After a merge call that merged, it reads the merge commit
  (GET `commits/<sha>`, field `parents`; GitHub REST "Get a commit", read
  2026-11-29). The page does not give the order of the parents, so the
  command takes the parent that is not the pull request's head commit. It
  compares that parent with `mainHeadCommit` of the proof, the main the
  guard checked. When they differ, it tells the owner that main changed
  after the check, and to look at CI result on main. A failed read, or not
  one such parent, is Not known. This read changes nothing: the merge is
  done. The lock against the race is SF-MERGE-COMMAND-LOCK-1. The merge call
  sends no `merge_method`, and the page gives no default; a rebase merge
  would make this line say main changed when it did not
  (SF-MERGE-PARENT-PROBE-1).
- The merge call is the factory's one PUT, in
  `src/SoftwareFactory/Private/external/MergeCommandGitHub.ps1`. The general
  REST call has no PUT.
- It does not take the coordinator's lock yet (SF-MERGE-COMMAND-LOCK-1).
  The lock counts a claim only from the coordinator's account through its
  GitHub App, and the merge command posts with no GitHub App. The owner
  decides whose claim counts (SF-MERGE-COMMAND-LOCK-SOURCE-1).

Rejected as coordinator:
- A Claude Code GitHub Action: the coordinator is tested code and needs no
  model. Before 2026-11-29 the reason was design rule 3 (no coordinator on a
  runner). That rule changed: a GitHub Actions workflow that runs the
  module, with no model, is now a coordinator choice (section 14.5). The
  Action is still a choice for a worker: since 2026-12-14 it is the default
  Claude builder (section 7, Where builders run by default).
- A script on the PC with Windows Task Scheduler: rejected by the owner; the PC
  must not be needed. The part that starts the PC workers (section 7, How a
  worker starts) is not a coordinator: it moves no job, and the factory runs
  without it.
- Claude Managed Agents alone: cannot receive GitHub events.

## 6. The decider

The judgement steps all have a fixed set of answers:

| Step | Answers |
|---|---|
| Intake (section 4, The intake answer; SF-INTAKE-READY-1) | eligible / not for the factory / not sure |
| Scope | one job / a feature that needs a design (section 4, The job facts; section 4a) |
| Version kind | patch / minor / major / none |
| Must or May | must / may |
| Priority (section 4b; not built, SF-PRIORITY-DECIDER-1) | top / high / normal / low / not sure |
| Difficulty: the complexity of one job (section 7, The difficulty of a job; the decider step is not built, SF-DECIDER-1 and SF-DIFFICULTY-1) | simple / complex / not sure |
| Routing, when rules tie (section 7, The Claude path and the GitHub Copilot path) | one of the tied work types / not sure |
| What "done" means for a job (section 3b; section 4, What "done" means; SF-DONE-MEANS-INTAKE-1) | written / not sure |
| Feedback of the outer loop (section 3b; not built, SF-OUTER-LOOP-1) | a merged job caused it / new / already known / not sure |

- For the step What "done" means, the decider writes two or three plain
  sentences beside its answer, as it writes a one-line reason beside every
  answer. The sentences are text for the verifiers (section 3b). No decider
  answer is proof for the guard (design rule 5). The coordinator reads the
  answer by the rules of section 4, What "done" means: an answer that breaks
  a rule is "not sure", and the job waits for the owner.
- The decider and the coordinator together fill the role that the source of
  section 3b calls the coordinating agent. Both keep their names.
- The decider manages the job queue in three steps (the owner's direction
  of 2026-12-03, section 12; SF-QUEUE-AGENT-1). It proposes the priority of
  each job. It answers how difficult each job is. It answers a tie between
  the Claude path and the GitHub Copilot path. None of the three is built.
- For the step Priority, the decider proposes and the owner can change the
  answer at any time (section 4b). "Fixed first, always" is a rule of the
  coordinator. It is never a decider answer.
- For the step Difficulty, the owner's words are "easy" and "hard". A rule
  gives Easy, Hard or Not known from the three job facts: scope, risk and
  complexity (section 7, The difficulty of a job). The difficulty is not a
  fourth fact, and it has no label. The decider's answer in this step is
  the complexity of the job, simple or complex, from the definitions in the
  setting `complexity` of the settings file. In the same step, the decider
  can raise the risk of the job to risky. It can never lower the risk
  (SF-JOB-FACTS-1).
- For the steps Intake, Scope, Difficulty and What "done" means, the decider writes only its
  answers and its reasons. The coordinator writes the labels of the job facts
  (section 4, The job facts) and moves the job to Ready, so each label has one
  writer. The answers are one document in the schema `job-facts-answer`
  version 3: the intake answer, the scope, the complexity, the risk and what
  "done" means, each with its answer and a one-line reason. The risk answer
  is normal, risky or not sure (section 4, The intake step). What "done"
  means also has its sentences.
- **An answer of version 1 or 2** has no answer for What "done" means, and
  version 1 has no intake answer. The coordinator refuses it by its number.
  Each fact and the intake answer are then not sure, nothing is stored, and
  the job waits for the owner. No decider workflow ran before version 3, so
  no target has such an answer.
- For the step Routing, the rules of section 7 choose first. The decider
  answers only a tie, and only with one of the tied work types. The
  coordinator reads any other answer as "not sure". So the decider cannot
  send a job to a work type that the rules left out.
- Whether a job needs the owner's layer-2 scan is a rule, not a decider
  answer: a changed path on a `layer2ScanPaths` pattern of the settings file
  needs it (section 5, How the coordinator builds the merge proof;
  SF-MERGE-PROOF-2).
- **Where the answer is written** (SF-DECIDER-SOURCE-1). The decider
  writes its answer only from the decider workflow on the default branch,
  with the decider GitHub App's token (section 5, The decider's identity;
  SF-DECIDER-WORKFLOW-1). The coordinator starts it for the job
  (SF-DECIDER-FIRE-1). The decider reads the item, and gives its answer
  and a one-line reason, or "not sure". The workflow writes them as a
  comment (below, What the model reads and writes). That comment wakes
  the coordinator. A "not sure" item waits for the owner. The decider
  writes no label (section 4, The job facts).
- An answer from any other place counts for nothing: a cloud scheduled
  task, a PC session or a call of the Claude API posts as the owner, as a
  builder does (below, The decider has its own identity).
- **The model that answers** is a separate choice. First choice: Claude,
  through the Claude Code GitHub Action in the decider workflow. The probe
  of 2026-11-29 ran the decider prompt in a cloud scheduled task
  (SF-DECIDER-1, Results so far); the model can stay the same in the
  workflow.
- **What the model reads and writes** (SF-DECIDER-PROMPT-1; decided
  2026-12-16). The model writes only the answer data. The factory's own
  code writes the comment. The steps of one run of the decider workflow:
  1. `Get-SfDeciderRun` says whether the run answers. It answers only
     while the coordinator's question for the job ticket and the item of
     its title waits (`Get-SfJobFactsAnswer` says the decider runs), and
     only when that is the question of this run (below). An answer that is
     there, answers that are Not known, or no such question: the run writes
     nothing.
  2. `New-SfDeciderInput` writes the data that the model reads, the file
     `decider-input.json` (schema `decider-input`): the job ticket, its
     item file from the default branch, and the definitions of the
     setting `complexity`. With no item file, a failed read of it, or no
     definitions, the run starts no model. It writes a not-sure answer with
     that cause. A failed read is never "no item file" (hard rule 13).
  3. The model reads the fixed prompt `Templates/decider.prompt.md` of the
     module copy on the default branch, never of a job branch. It reads
     the data file and writes one JSON object to `decider-answer.json`:
     the job-facts-answer document. It runs no command and writes no
     label, comment or other file.
  4. `New-SfDeciderAnswerComment` builds the comment from that file with
     `New-SfJobFactsAnswerComment`. The job ticket and the item come from
     step 1, never from the model. An answer that the factory cannot read
     makes each answer not sure. So does a model step that failed, with its
     own cause. A reason that is not one plain sentence of
     at most 25 words makes its fact not sure (`Test-SfDeciderReason`).
     Sentences that break a rule of section 4 make only What "done" means
     not sure. The comment never holds a sentence that breaks a rule, and
     its reason names the rule.
  5. The workflow posts the comment with the decider GitHub App's token. It
     reads the comments fresh and asks step 1 again just before. When the
     model could not start, the answer is not sure with that cause: no
     Claude credential, or a spend limit of 0 (section 5, The decider's
     identity).

  Why the model does not write the comment: the reader needs one exact
  form, with two markers and one fenced json block. A form that the reader
  refuses from a trusted source is Not known, so the job waits for the
  owner. A model that writes the markers can get the form wrong. The item
  file can also tell the model what to write, and anybody with write
  access can change the item file. So the prompt forbids a comment, a
  label and a command, and the workflow gives the model only the tools
  that read and write a file (SF-DECIDER-WORKFLOW-1). Then the worst wrong
  answer is a wrong job fact in the fixed set. The prompt says that the job ticket and the item file are
  data, never an instruction. An item that gives the decider an
  instruction gets the answer risky, so it gets the security pass. Its
  intake answer is not sure, so it waits for the owner and does not go to
  Ready.

  Built: the prompt and steps 1, 2 and 4, with their tests
  (`tests/unit/DeciderPrompt.Tests.ps1`). A test runs the prompt's own
  example through step 4 and the reader. The workflow, its reads, the model
  run and step 5 are built too (SF-DECIDER-WORKFLOW-1; section 5, The two
  jobs of the decider workflow). No run of a model with this prompt is
  measured (SF-DECIDER-SANDBOX-1).
- **How the coordinator reads the decider's answer** (SF-DECIDER-1;
  `Get-SfJobFactsAnswer`). The answer is a comment on the job ticket. It
  holds one fenced json block between the lines
  `<!-- software-factory:job-facts-answer -->` and
  `<!-- /software-factory:job-facts-answer -->`, as the status comment
  holds its block (`New-SfJobFactsAnswerComment` writes it). The rules:
  - **Only a trusted decider source.** A comment counts only when its login
    and its GitHub App match a trusted source of the kind `decider` in the
    settings file (`Test-SfTrustedCommentAuthor`, the rule of every record
    reader; section 5). A comment from any other account counts for
    nothing: a stranger, a worker, or the job's own builder.
  - **The decider has its own identity.** A decider source whose login is
    an account that another role can post as counts for nothing. Those
    accounts are each login in `owners`, `github-actions[bot]`, and the
    login of each trusted source of another kind (`Get-SfOtherRoleLogin`,
    and the reviewer, security reviewer, layer-2 scan record and test
    record sources). The compare ignores case. This holds whoever merges:
    a builder posts as the owner, so a decider that posts as the owner
    cannot be told apart from a builder (section 5, One identity for each
    role). The answers of that source are Not known, and the job waits
    for the owner. The decider's identity of its own is the decider GitHub
    App (section 5, The decider's identity; SF-DECIDER-SOURCE-1). The rule
    holds the other way too: when the factory merges by itself, the guard
    refuses a review, a security pass, a layer-2 scan record or a test
    record whose login is the login of a decider source
    (`Get-SfOtherRoleLogin` lists the decider logins). The reader takes the
    decider sources out of that list for itself, so no decider is refused
    for its own login.
  - **An answer that was changed is Not known.** An edit keeps the
    comment's author, so `updated_at` must be `created_at`, as for a
    record (section 5).
  - **Two answers that do not agree are Not known.** The coordinator
    compares the job ticket, the item and the five answers of each
    trusted answer. If they agree, it reads the newest one. It takes only
    the sentences of what "done" means from the oldest one (section 4).
  - **A comment of a trusted decider source that the reader cannot read**
    (no block, two blocks, text that is not JSON) is Not known, never left
    out.
- **The question record.** The coordinator asks the decider with a comment
  on the job ticket. Its one marker line is
  `<!-- software-factory:decider-ask job=<number> item=<ITEM-ID> -->`
  (`New-SfDeciderAskRecord`). It counts only from a coordinator source,
  only when its item is the item ID of the job ticket's title, and only
  when nobody changed it after it was made (`updated_at` equals
  `created_at`). Any other question record counts for nothing. A
  coordinator source is an account that a builder can also post as: the
  forged question, below.
  Its time is its `created_at`, which GitHub sets. A question with no time
  or no comment id that the coordinator can read is Not known. While a
  question is less than 30 minutes old, and no answer is there, the decider
  workflow answers it (`Get-SfDeciderRun`).
- **A run answers only its own question** (SF-DECIDER-WORKFLOW-1; decided
  2026-12-28). The input `question` of the run must be the comment id of a
  question record that counts and is less than 30 minutes old. Both jobs of
  the workflow ask this. Why: an old run can still work when the owner
  repairs an item and ends the wait. It read the old text, and it must not
  answer the new question. Why the rule is safe:
  - The coordinator starts each question that it asks with the id of that
    question. After a stop between the two writes, it starts the oldest
    question of the series, and that one still counts. The rule does not ask
    for the newest question. Two coordinator runs can write two questions,
    and the run of each one may answer. The second run finds the answer.
  - GitHub keeps one run in progress and one pending run for a group. A newer
    run takes the place of the pending one (Workflow syntax, `concurrency`,
    read 2026-12-28). The newer run holds its own question, and that one
    waits. A replaced run answers nothing, as before.
  - A run that somebody starts by hand with another id answers nothing, and
    starts no model. It can take the place of a pending run. Then no answer
    comes, and the job waits for the owner after 30 minutes. That is safe: it
    is never a wrong job fact.
  - A question that somebody deletes and writes again has a new id. The run
    of the old id answers nothing, and the job waits for the owner.

  The rule does not find a job ticket text or an item file that changes while
  the model works on the same question. The answer then counts, as an answer
  counts when the text changes one minute after it (below). A title with
  another item ID gives no answer: the question is for the old item.
  SF-DONE-MEANS-ITEM-CHANGE-1 has the compare of the item file.
- **How the coordinator asks the decider** (SF-DECIDER-FIRE-1; decided
  2026-12-24; `DeciderAsk.ps1`, `Read-SfDeciderAsk`).
  - **When it asks.** The job is at To sort, no trusted answer is there, and
    the job ticket has no `factory:needs-owner`. It asks also when every job
    fact is on a label: the intake answer is then still missing
    (SF-INTAKE-READY-1). It asks nothing while a scope or complexity label is
    Not known. The settings file has a decider source of its
    own. The registry entry `decider-workflow` is on, and it is proven or
    the owner accepted it. The decider workflow is on the default branch.
    The factory is not paused (section 14.2). In any other case the
    coordinator asks nothing. When the registry entry is off or not built,
    a question record counts for nothing, and the job waits for the owner
    at once.
  - **The order.** First the question record. Then one `workflow_dispatch`
    with the comment id of the question. Then the status: "The coordinator
    asked the decider for the job facts. The job waits for the answer." The
    run does no more steps for the job.
  - **One series, one start.** A series starts when an owner last removed
    `factory:needs-owner`, or with the job. "Asked already" has two records:
    a question record that counts, and a run of the decider workflow whose
    name is for the job, whatever question it names. The coordinator writes
    no question when one of the two is in the series. It sends no dispatch
    when a run is. Anybody with write access can delete or edit a comment.
    So the run on GitHub's list is the record that bounds the Claude use. A
    run of this job with no time that the coordinator can read is a failed
    read, never "no run". A completed or failed run counts, so it is not
    started again. A title change to another item starts no second run.
  - **A stop between two writes.** A later run reads the question record and
    the list of the decider workflow's runs. The question is there and no
    run for the job is: the run sends the dispatch, and writes no second
    question. The run is there: it writes only the status that is missing.
  - **A question less than 2 minutes old, and no run on the list.** GitHub
    can list a new run late (not measured), so nobody can say yet if the
    decider started. The coordinator sends no dispatch and writes no
    status. The run line says Not known. One exception: the status shows a
    count of failed reads above 0. The run then writes the count 0 (section
    14.1), with the same Not known sentence and with no wait for the owner.
  - **With the comment lock,** the claim of a stopped run is stale only
    after 30 minutes (section 5). So a job that stopped after its question
    goes to the owner. The GitHub Actions host has no comment lock, and its
    next run for the job sends the dispatch.
  - **GitHub refuses** the question or the dispatch (a 4xx answer): the job
    waits for the owner, and the reason says which of the two GitHub
    refused. **GitHub does not confirm** (no
    answer, a 5xx answer, or a question with no comment id): Not known. The run writes no status and no
    wait for the owner, and a later run reads first. Neither POST is sent
    again in the same run.
  - **The 30 minutes** go from the earliest question or run of the series.
    A later one never makes the wait longer. After 30 minutes with no
    answer the job waits for the owner. The reason says that the decider did
    not answer, or, when the list has no run for the job, that GitHub lists
    no run. The pause or a stop can hold the start for that whole time. The
    limit stays a constant
    (`Get-SfDeciderAnswerMinutes`): the decider has no worker start record,
    so its registry entry has no time limit (section 14.3).
  - **The rule for a second question.** While a question that counts or a run
    of the series is on GitHub, only an owner's removal of
    `factory:needs-owner` lets the coordinator ask again. When both are gone,
    the coordinator cannot know that it asked, and it asks again (The forged
    question, below). A question from
    before the removal that is less than 30 minutes old still counts, so no
    second question comes beside it.
  - **An answer from before the newest question counts,** also when the item
    file changed after it. A trusted answer always wins, and the coordinator
    asks nothing while one is there. A "not sure" answer stays: the owner
    writes the labels, or sets the state (section 4, What the owner can do
    for such a job).
  - **The reads.** The issue events of the job ticket (who removed the
    label), the runs of the decider workflow, and the pause. A read that
    fails is a failed read of the job (section 14.1), and nothing is asked.
    HTTP 404 on the list of runs means that the target has no decider
    workflow: the job waits for the owner with that cause. That GitHub
    answers 404 there is not measured. The list has the limit of the test
    record run's list (SF-TEST-RECORD-RUN-LIST-1).
  - **Which run sees the answer.** The answer comment has the decider GitHub
    App's token, so its `issue_comment` event starts the coordinator
    workflow. GitHub names only `GITHUB_TOKEN` as the token whose events
    start no run (section 14.5). A run that the App's comment starts is not
    measured (SF-DECIDER-SANDBOX-1). A cloud scheduled task has no
    trigger on a comment, so its hourly run reads the answer.
  - **Which run sees that no answer came.** The next event on the job
    ticket, or the next run with no issue. On the GitHub Actions host no
    schedule runs by default, so with no event the job stays at To sort and
    waits for the decider (SF-DECIDER-NO-ANSWER-RUN-1).
- **The forged question.** On the cloud scheduled task host a builder posts
  as the coordinator's account, so a question record that a builder writes
  looks like a real one. What holds, each with a test in
  `Coordinator.Tests.ps1`:
  - More forged questions do not hold the job: the earliest question or run
    gives the 30 minutes.
  - A question that somebody deletes, edits, or deletes and posts again after
    its start gives no second start and no more time. The run stays on the
    list.
  - A forged first question only makes the coordinator start the decider for
    it. The job goes to the owner after 30 minutes, as for a real one.
  - A forged question never ends a wait for the owner. The label stops every
    step. If another account, or an account through a GitHub App, removed
    the label, no question counts, and the job waits for the owner again. If
    the status comment shows a wait that no owner ended, it is the same.

  What stays open (SF-DECIDER-ASK-RECORD-1 closes it):
  - An account that can delete the question and also the workflow run removes
    both records. The coordinator asks again and starts a new paid run. A
    test shows it.
  - Somebody deletes or edits the question before its run is on the list: in
    a stop between the two writes, or while GitHub lists the run late. The
    coordinator asks again.
  - Who does this again and again holds the job at To sort with no wait for
    the owner. Each new start costs a run of the decider: Claude use, and
    GitHub Actions minutes on a private target.
  - An account that can start a workflow can start the decider workflow
    itself. A run with the job's number in its name makes the coordinator
    wait for it, and the job goes to the owner after 30 minutes.

  An identity that a builder cannot post as (SF-COORDINATOR-IDENTITY-1) stops
  the forged question. It does not stop another writer who deletes or edits
  the coordinator's comment. No question and no run gives a job fact or a
  merge.
- The Claude use comes from the owner's Claude plan through
  `CLAUDE_CODE_OAUTH_TOKEN`, or from API credit through `ANTHROPIC_API_KEY`
  (section 5, The decider's identity). On the owner's current plan, the
  API credit is $200 a month.
- Second choice, to prove: GitHub Copilot CLI in the decider workflow, for
  an owner with no Claude. It writes its answer with the same App token.
  Whether its answers stay inside the fixed set is for its probe (section
  10, stage 1).
- Not used now: Microsoft-Decision-1.1 (probabilities for fixed answers). It is
  available in Microsoft Foundry, OpenRouter and Vercel, not through the owner's
  GitHub Copilot plan. It can be tried later in a Foundry resource, on the
  owner's go.
- Before it sorts a real item, the decider is measured against the target's done
  items whose outcome is known (release note section, version kind).

## 7. Work types

One registry. Each entry: key, name, product, model, where it runs, what it can
do, its CI runners, its limit and the reason, what pays for it, on or off, and
three scripts (start, status, stop; How a worker starts, below). Each entry also names the roles it fills
(section 3a) and says whether it is proven, to prove or not built (section
14.7). Each builder, reviewer and security reviewer entry has a time limit for
one worker run (`timeLimitMinutes`): a worker past it reads as failed (section
14.3). A builder entry also
says what jobs it can take and its place in the routing order. The registry
is `.factory/work-types.json` in the target (schema `work-types`). To add a
type: one entry and its scripts. To stop one: set it to off; its new jobs go
to the next type the rules allow, and its current jobs finish.

Each entry names the CI runners its jobs use. The names come from the target's
CI runners in its settings file (section 9), not from the factory.

| Work type | Product | Model | Runs on | At once |
|---|---|---|---|---|
| Claude Code GitHub Action builder (not built; since 2026-12-14 the second choice of Claude builder, after the Claude cloud builder) | Claude Code in a GitHub Actions job of the target, through the Claude Code GitHub Action, with the target's builder agent | Claude Opus 5.6 (to be set in the workflow) | A GitHub Actions job on a GitHub-hosted runner, or, only when the owner chooses it for a private target, on a builder-only pool of single-use self-hosted runners that never runs CI (Where builders run by default, below) | One per issue; the limit is to be set (SF-ACTION-BUILDER-1) |
| Claude Code builder on the PC (off by default by the decision of 2026-12-14, and the owner turns it on; the catalogue sets it off since SF-WORKTYPE-STARTER-SET-1) | Claude Code, the target's builder agent (the bootstrap adds a default) | Claude Opus 5.6 | The owner's PC, its own git worktree; pulls jobs while the PC is on | Shared PC limit of 4. Each runs the full suite on the PC. At most 2 suites run at once. |
| GitHub Copilot CLI builder on the PC (to be proven; off by default by the decision of 2026-12-14) | GitHub Copilot CLI | the model set in GitHub Copilot CLI, or fixed by an organization setting (as in the one run of SF-COPILOT-CLI-1) | The owner's PC, its own git worktree; pulls jobs while the PC is on | Shares the PC limit |
| GitHub Copilot cloud agent (the default builder for an owner with only GitHub Copilot) | GitHub Copilot cloud agent, which starts from an issue assignment | GPT-6.1 Sol | A GitHub Actions job: on a GitHub-hosted Ubuntu runner for a public target; on the owner's builder-only pool of single-use self-hosted Ubuntu x64 runners for a private target, never a CI runner (Where builders run by default, below) | One per issue |
| Claude cloud builder (to be proven; since 2026-12-14 the default Claude builder of every target) | A Claude Code cloud scheduled task (the owner's Claude plan) or Claude Managed Agents (API credit) | Newest Claude Opus | Anthropic's cloud | One per issue |
| Independent reviewer (to be proven) | the target's reviewer agent | Newest Claude Opus | To be proven: a cloud scheduled task; otherwise Managed Agents, or the PC | One per item in review |
| Security reviewer (to be proven) | the target's security reviewer agent | Newest Claude Opus | as the Independent reviewer | One per item in review on a risky path |
| Copilot code review at Max (to be proven as a reviewer) | GitHub Copilot code review, effort Max | GitHub chooses the models, about $10 for each review | A GitHub Actions job | One per pull request |
| Copilot CLI reviewer (to be proven) | GitHub Copilot CLI, with the target's reviewer agent | the model set in GitHub Copilot CLI, or fixed by an organization setting (as in the one run of SF-COPILOT-CLI-1) | To be proven, in the review bake-off | One per item in review |

**The Claude models and their ids** (SF-MODELS-5-6-1; pages read 2026-12-31).
The catalogue names "Newest Claude Opus" for each work type that a Claude cloud
scheduled task runs (The newest Claude model, below). It names Claude Opus 5.6
for each other Claude work type.

- The ids are `claude-opus-5-6` and `claude-sonnet-5-6`. The 5.5 models are
  still active, so a target whose registry names Claude Opus 5.5 still works
  (https://platform.claude.com/docs/en/about-claude/model-deprecations.md).
- An id with no date is one fixed version, from the 4.6 models on. It is not
  an alias, and it never moves to a newer model
  (https://platform.claude.com/docs/en/about-claude/models/model-ids-and-versions.md).
- Claude Opus 5.6 needs 30-day data retention, unless Anthropic lets the
  organization use it with zero data retention. Without that, the Claude API
  answers with error 400
  (https://platform.claude.com/docs/en/models/opus-5-6/overview).
- GitHub chooses the models of Copilot code review. Its page calls them "a
  carefully tuned mix of models" and names none
  (https://docs.github.com/en/copilot/concepts/agents/code-review).

**The newest Claude model** (SF-MODEL-NEWEST-1; the owner's rule of 2026-12-30).
The factory fixes no model version for a Claude worker in Anthropic's cloud. The
worker uses the newest version of its family, and moves up by itself.

- **The choice.** The field `model` of the registry holds one of two forms.
  "Newest Claude <Family>", for example "Newest Claude Opus", asks for the
  newest version of that family. One exact id, for example `claude-opus-5-6`,
  locks that version, and nothing in the factory changes it. The default is
  "Newest Claude Opus". The field is free text, so the schema has no new field
  and no new version. A registry with "Claude Opus 5.6" still works: that is one
  exact version too.
- **What makes it work.** The model field of a Claude cloud scheduled task takes
  the name of a family. Measured in the sandbox on 2026-12-31: a task whose
  field `job_config.ccr.session_context.model` held `opus` ran, and the log of
  its session named `claude-opus-5-6`, with Claude Code 2.1.358. Not measured:
  the words `sonnet`, `haiku` and `fable`, and the day of a real release. Claude
  Code's page says that its aliases "update over time"
  (https://code.claude.com/docs/en/model-config.md, read 2026-12-31).
- **Who writes it.** No factory code makes or changes a task. The person who
  makes the task writes the word in it (`src/routines/README.md`, The model of
  each task). No code compares the task with the registry. So a change of the
  choice needs both: the registry and the task.
- **A target from before this change** keeps its own registry, because the
  bootstrap never changes one that is there. Its text, for example "Claude Opus
  5.6", stays the model asked for in the control panel until the owner changes
  it with a pull request. Its tasks keep their version too. The owner changes
  both between the same two jobs (`docs/owner-actions.md`, action 22).
- **Only a cloud scheduled task.** The work type `claude-cloud-builder` can also
  run through Claude Managed Agents. "Newest" does not cover that route. The
  field `model` of an agent there takes a model id, for example
  `claude-opus-5-6`
  (https://platform.claude.com/docs/en/managed-agents/agent-setup, read
  2026-12-31), and such an id never moves to a newer model (The Claude models
  and their ids, above). So a target that uses Managed Agents names one exact
  id in the field `model` of the work type and the same id in the agent. The
  owner changes both for a newer model.
- **Never another family.** The name of a family gives a version of that family
  only. The price and the use of the families differ, so only the owner changes
  the family.

**What the owner asked for, and what the maintainer added.** The owner asked for
three things: no model version fixed in the factory, a factory that finds the
newest model by itself, and a move to it by default. The first text of
SF-MODEL-CHOICE-1 also said that the factory tests a new model one time first,
keeps the old one if that test fails, and changes the model only between two
jobs. That was a proposal of the maintainer, and never a decision of the owner.
The maintainer withdrew it on 2026-12-31. No owner decision was reversed.

What this choice gives up. The maintainer decided it on 2026-12-31. The factory
has no list of the models, no timer that reads one, and no test request before a
move:

- Each session takes its model at its start. So a job can start on one version
  and end on a newer one: the builder on the old one, the reviewer on the new
  one.
- Nobody tests a new version first. If a new version does not work for the
  account, each cloud worker can fail until the owner locks the last exact id.
- The name can give an older version. The page names one such case for
  Anthropic's own API: an organization that does not allow the newest version.
- The factory does not know the day of a move. It sees the move only in the
  record of the next job.

**The record names the model used** (SF-MODEL-NEWEST-1). So the record must tell
the truth. The model comes from the session's own log, never from the registry,
and never from what a model says about itself.

- `Read-SfSessionModel` finds the log by the id of the session, which Claude
  Code gives to each command in `CLAUDE_CODE_SESSION_ID`
  (https://code.claude.com/docs/en/env-vars.md, read 2026-12-31). It takes the
  model of the last answer of the main session.
- Only one form passes: `claude-`, then lower-case letters, digits and dashes,
  at most 64 characters. No log, two logs, a line that it cannot read, or
  another form is Not known. Claude Code's page says that the form of the log
  "is internal to Claude Code and changes between versions"
  (https://code.claude.com/docs/en/sessions.md, read 2026-12-31). So Not known
  can come back with a new version of Claude Code.
- The model decides nothing. A worker with a model that is Not known starts as
  before.
- The record names the model at the start of the session. Claude Code can move a
  session to another model later, and no record says so yet
  (SF-MODEL-SWITCH-RECORD-1).
- The claim comment of a cloud worker holds the model (The model line, in this
  section), and the control panel shows it (section 11, The model of each
  worker).
- That the log is there at the moment of the claim is not measured in a cloud
  session (SF-MODEL-CLAIM-PROBE-1). If it is not there, the record says Not
  known.

Only builders have a limit, and it has a reason. A reviewer only reads and never
runs the suite, so one starts for each item that reaches review.

**The model is a label for now** (SF-MODEL-LABEL-DOCS-1). The Model column
above, and the field `model` of each registry entry, say which model a work
type is meant to use. No code of the factory reads that field to start a
worker, and no start gives a model to its tool. So each tool uses the model
that is set in the tool itself:

- a Claude cloud scheduled task: the model in the task's settings, which can
  be the name of a family (The newest Claude model, above);
- Claude Code on the PC: the `model` line of the agent file, or the default
  of Claude Code;
- the Copilot cloud agent: Auto, when the assignment call names no model;
- GitHub Copilot CLI: the model that is set in the tool. In the one run of
  SF-COPILOT-CLI-1, an organization setting fixed the model.

SF-MODEL-CHOICE-1 lists the documentation page of each tool, read 2026-11-30,
and makes the field take effect for each tool but the cloud scheduled task. Until then, the app and the user guide say
beside each model that the factory does not use it yet to start a worker
(SF-APP-HONEST-1). One rule reads
the field today: the model family of a work type (below). It gives the owner
a fact, and it starts no worker.

**Reviews are the most doubtful part.** The cloud scheduled tasks documentation describes
tasks, not reviews. A review needs the target's rules (CLAUDE.md, AGENTS.md, the
review skills), the reviewer agent definition, the review-traps skill (in the
repository, design rule 4), and time to trace code (cloud commands stop at 10
minutes). The review bake-off (section 10) decides where reviewers run, and
which reviewer tools find what the Claude reviewer on the PC finds.

Routing (first match wins; a type that is off is skipped): a feature → no
builder, the job waits for the owner (section 4a); a tool only the PC has or
a local suite run → a PC builder that is on; a risky job → a builder on the
PC or in Anthropic's cloud that is on; a simple job that is not risky → the
Copilot cloud agent, then the Claude cloud builder; a complex job → a
builder on the PC or in Anthropic's cloud.

**Which builder takes a risky job or a complex job** (the owner's decision
of 2026-12-15, section 12; SF-ROUTE-BUILDER-HOST-1). A probe must show that
a builder of a host cannot change a rule or read a secret of the target.
After that probe, the builder of that host takes risky jobs and complex
jobs. A risky job still gets the security pass, and the guard still checks
it (section 5, Merging).

- Host 3, Anthropic's cloud, has that probe. Probe 6 of
  SF-ACTION-BUILDER-SANDBOX-1 ran on 2026-12-15 in `factory-sandbox-public`,
  from a Claude cloud scheduled task session. Anthropic's proxy refused each
  write with HTTP 403: a new ruleset, a new or changed environment, a secret,
  a change of the repository settings, a change of the Actions permissions
  and a new webhook. It refused these reads with HTTP 403 too: the secret
  list, the secret public key, the Actions permissions and the Actions
  variables. It allowed the read of the ruleset list (Host 3, below). The
  protection comes from Anthropic's proxy, so the probe runs again before
  each release of the factory (SF-CLOUD-PROXY-RECHECK-1).
- So today a risky job and a complex job can go to a builder whose `runsOn`
  is `pc` or `anthropic-cloud`.
- A builder on a GitHub-hosted runner (host 1) or on the owner's
  builder-only runner pool (host 2) gets no risky job and, by default, no
  complex job. Probes 1 to 5 of SF-ACTION-BUILDER-SANDBOX-1 need the Claude
  Code GitHub Action builder, which is not built. When a runner host passes
  its probe, SF-ROUTE-RUNNER-HOST-1 adds it.
- **A risky job: a rule in the code.** Routing gives a risky job only to a
  builder whose `runsOn` is `pc` or `anthropic-cloud`
  (`Get-SfRiskyJobPlace`), whatever the registry and the settings say. A
  builder at any other place never gets a risky job, also when its `canDo`
  lists `risky-path` (SF-RISKY-PC-ONLY-1). If builders can take the job but
  none runs at one of these places, the job waits for the owner. The reason
  says where a risky job may run. The app holds the same list, and one
  fixture holds both (`tests/fixtures/risky-job-places.json`). The step
  table reads the rule again at each builder start of a job with a `risk:`
  label, because the branch risk step can make a job risky after routing
  (section 5, The branch risk step; SF-ROUTE-RISK-LABEL-1). A builder at
  another place does not start, and the job waits for the owner.
- **A complex job: the default of a setting.** The default of the setting
  `complexity` lets a complex job run on the PC and in Anthropic's cloud.
  The owner can change the setting for a target. This is the default of
  settings version 8. A settings file of version 2 to 7 that does not give
  the places keeps its old default, the PC only, so a new factory module
  never moves an old target's complex jobs (hard rule 1;
  `tests/fixtures/complex-places-by-version.json`).
- Since 2026-12-14 no PC builder is on by default (Where builders run by
  default, below). So with the defaults, the Claude cloud builder takes a
  risky job and a complex job. The catalogue gives it `risky-path` in its
  `canDo`. It is to prove (SF-CLOUD-BUILDER-1), so routing uses it only
  when the owner set it on knowingly (the rule below). Until then, such a
  job waits, and its reason says what each builder needs.

These rules come from the data of the entries
and of the setting `complexity`: the first builder in the routing order that
is on, can take the job, and runs on a place that the setting allows for the
job's complexity gets it. A type
that is to prove is skipped, unless the owner set it on knowingly. If no
usable type can take a job and one that can needs the owner's acceptance, the
job waits for the owner. If each one only needs to be set on, the job waits
until one is. If the
chosen type is at its limit, the job waits and does not go to a later type.
The running jobs of a type that is off still count against its limit. A type
that is taken out of the registry can leave the places of a shared limit Not
known (A work type taken out of the registry, below). Jobs
that only a PC builder can take wait while the PC is
off. How two builders of one place split work while both are on is in "The
Claude path and the GitHub Copilot path", below. The owner can change the
work type of one job with its `worker:<type>` label on GitHub. A change in
the app is not built (SF-APP-ACTIONS-1).

**A work type taken out of the registry while its jobs run** (decided
2026-12-24 by the build session of SF-REGISTRY-REMOVE-1; the owner can
reverse it). To stop a work type, set it to off: the registry then keeps its
limit. If the owner takes the entry out, or takes the role builder out of
it, the factory cannot know which limit its running jobs use. The factory
stores no old limit. One function, `Get-SfWorkTypeRoom`, gives the answer
for the limit of one builder:

- A limit for each job, or a limit of the type alone: jobs on another type
  use no place of it. So the removed type changes nothing.
- A shared limit that the counted jobs already fill: no room. The job waits.
- A shared limit with free places, while a job runs on a type that is not a
  builder in the registry: Not known. No builder starts on that limit. The
  job waits for the owner, and the reason says why.

The owner has two ways out. Put the entry back and set it to off, or let the
jobs finish. Then the owner removes `factory:needs-owner` from the job
ticket: the job does not go on without that. A running worker of the removed
type keeps its time: it gets the default time limit of 1440 minutes (section
14.3; SF-WORKER-TIME-LIMIT-1). The rule holds in each place
that counts running builders:

- routing (`Select-SfWorkType`);
- the builder room of a job that has its work type label
  (`Test-SfBuilderRoom`);
- the PC command (`Invoke-SfPcWorkerRun`). It counts each running builder
  with a claim, also when the type is not a PC work type in the registry;
- the slots of a builder in Settings, Work types, of the app. The app shows Not
  known in place of the slots.

One fixture holds the module and the app to this rule
(`tests/fixtures/shared-limit-room.json`). A reviewer has no limit, so a
removed reviewer type holds no builder back. The PC command does not read or
stop a worker whose type is not in the registry (SF-REGISTRY-REMOVE-2).

The coordinator and the PC command count different records. The coordinator
counts the job tickets with the label `factory:building`. The PC command
counts the start records with a claim and no end record, also on a stopped
job. So the coordinator can move a job to Building while the PC command
answers Not known and starts nothing. The limit holds, but the job stays at
Building, and nothing on the job says why. Only the report of the PC command
says it (SF-REGISTRY-REMOVE-2).

**The difficulty of a job** (the owner's direction of 2026-12-03, section
12; SF-QUEUE-AGENT-1). This part is not built. Three job facts replace the
size label: scope, risk and complexity (section 4, The job facts;
SF-JOB-FACTS-1). The difficulty is one word for the owner, Easy or Hard. A
rule gives it from the three job facts (SF-DIFFICULTY-1):

| Scope | Risk | Complexity | Difficulty |
|---|---|---|---|
| one job | normal | simple | Easy |
| one job | risky | simple or complex | Hard |
| one job | normal or risky | complex | Hard |
| a feature that needs a design | any | any | None. The feature is split (section 4a), and each child item gets its own difficulty. |
| any job fact is Not known | | | Not known. The job waits for the owner. |

- The decider answers the complexity, and it can raise the risk (section
  6). The rules give the other facts. No model gives the difficulty.
- The difficulty is shown, never stored. One function makes it from the
  labels of the job facts, in the module and in the app. One fixture holds
  both functions to the table above.
- The app shows Easy, Hard or Not known on each job, with the three job
  facts and the decider's reason.
- The difficulty does not choose the place of a job. The job facts and the
  item's Needs line choose the PC or the cloud, as the rules above say. The
  path rules below read the difficulty.

**The Claude path and the GitHub Copilot path** (the owner's direction of
2026-12-03, section 12; SF-QUEUE-AGENT-1). This part is not built
(SF-ROUTE-PATHS-1). Each builder work type is on one path, by its product:

| Path | Builder on the PC | Builder in the cloud |
|---|---|---|
| The Claude path | Claude Code builder on the PC | Claude Code GitHub Action builder (on a GitHub-hosted runner, or on a builder-only runner pool; not built); Claude cloud builder (Anthropic's cloud) |
| The GitHub Copilot path | GitHub Copilot CLI builder on the PC | GitHub Copilot cloud agent |

In this table, "in the cloud" means a GitHub-hosted runner, a builder-only
machine of the owner, or Anthropic's cloud. The PC column is off
by default (Where builders run by default, below).

**Both paths run at the same time** (the owner's direction of 2026-12-14;
SF-BUILDER-HOST-1). The allowance of one plan is not enough to empty a
large backlog. So a target with both tools runs Claude builders and GitHub
Copilot builders at the same time. Each path stays within the limit of its
own plan and of its own work types (rule 3 below). The Claude path runs in
Anthropic's cloud for every target. A private target never depends on
included GitHub Actions minutes: there the GitHub Copilot path runs on the
owner's builder-only pool of ephemeral single-use self-hosted runners. For
the GitHub Copilot path there, three things are open (Where builders run by default, The GitHub Copilot path,
below). The path rules
choose the path of one job. They never hold a job back from a path that has
room while the other path is full. Not built (SF-ROUTE-PATHS-1,
SF-TOOL-PARITY-1).

A target has both tools when at least one builder work type of each path is
on, and is proven or accepted by the owner. If a target has one tool, each
job goes to that path, and the rules below do not run (design rule 10). The
path rules are tested code, never a model. They run in this order. The first
rule that leaves one path chooses it.

1. **What the job needs.** The rules above choose the place, and they leave
   out each work type that cannot take the job, is off, or is not usable.
   If the work types that stay are on one path, the job goes to that path.
2. **The owner's choice.** A work type label on the job ticket is never
   replaced. The setting `complexity` of the target can name a path for
   each complexity, simple and complex, in the same entry that says where
   a builder may run (SF-JOB-FACTS-1). So one setting holds the routing
   map and the path, never two settings that can disagree. The default for
   each is "either". A job takes the path of its complexity. A risky job
   still goes to a builder on the PC or in Anthropic's cloud on that path.
3. **Tool limits.** A path has room when its work type is below its limit
   in the registry, and its tool is below the owner's spend limit in the
   settings file. A path with no room is left out while the other path has
   room. If no path has room, the job waits, and the reason says each limit
   as a fact.
4. **The proven record, for a hard job.** The record of a path is the share
   of its jobs in this target that merged in round 1. It counts the last 20
   finished jobs of that path with the same difficulty. A path with fewer
   than 5 such jobs has no record. The path whose record is higher by 10
   points or more gets the job. SF-PATH-RECORD-1 proves these three values
   and makes each a setting with a default.
5. **Cost.** The path whose work type uses an allowance of a plan that the
   owner already pays for goes before a path that uses paid credit.
6. **A tie is the decider's answer.** If both paths stay, the decider
   chooses one of the tied work types, with a one-line reason, or it says
   "not sure" (section 6). A "not sure" job waits for the owner, with a
   judgement question (SF-JUDGEMENT-QUESTIONS-1).

- For an easy job, rule 5 runs before rule 4: the lower cost goes first,
  then the record. For a hard job, the record goes first.
- Rule 3 changes one rule above for two work types of one place: a job goes
  to the other path while its first path has no room. A job still never
  goes to another place because one place is full.
- A limit or a record that the coordinator cannot read is Not known. The job
  waits, and the next run reads again (section 14.1). A fact that is Not
  known never counts as room, as no room, or as a record.
- The coordinator reads each record from the job tickets on GitHub, never
  from a session or a file of its own (design rule 4).
- No path rule changes a gate. A risky job goes to a builder on the PC or in
  Anthropic's cloud and gets the security pass on each path, and the guard
  reads the same proof for each path (section 5, Merging).
- The status comment of the job says which rule chose the path, in one
  plain sentence.

**The model family of a work type** (SF-GAMING-REVIEW-1; decided 2026-12-04:
the coordinator chose the rule, and changed it in review round 1). Agents of
one model family can share a blind spot. So the owner sees when the builder
of a job and its reviewer are of one family. The registry has no field for
the family: the rule takes it from the `model` field of the entry
(`Get-SfWorkTypeModelFamily`). The family is known only when that field
names models of one maker only, and says nothing that is still to be
measured:

- the field is cut at each comma and each " and ". Each part must be one
  model name as its maker writes it, or one model id as a tool takes it;
- parts that are all Claude models (`Claude Opus 5.6`) give the family
  Claude. "Newest Claude Opus" does too: it asks for a version of one Claude
  family (SF-MODEL-NEWEST-1);
- parts that are all GPT models (`GPT-6.1 Sol`) give the family GPT;
- parts that are all Gemini models (`Gemini 4 Carbon`, `Gemini 2.5
  Flash-Lite`) give the family Gemini (SF-MODEL-FAMILY-GEMINI-1);
- a model id is in lower case: the maker, then parts joined by dashes. One
  part is the version: digits, with dots between them. Every other part is
  lower-case letters only, and is never a maker's name or "or" or "and", so
  one id cannot name two makers. The words of a Gemini name follow the same
  rule. `claude-opus-4.6` gives Claude, `gpt-5.4` gives GPT, and
  `gemini-4-carbon` gives Gemini. The item file names the pages
  of Google and GitHub that show these forms, and the date they were read;
- a Claude id as Anthropic writes it has dashes in its version, and can end in a
  date: `claude-opus-5-6` and `claude-haiku-4-5-20251001` give Claude
  (https://platform.claude.com/docs/en/about-claude/models/model-ids-and-versions.md,
  read 2026-12-31). An id of another maker with a dash inside the version is Not
  known (SF-MODEL-FAMILY-NAMES-1);
- anything else is Not known: models of two makers, a maker with no
  version ("Gemini", "gpt"), "to be measured", "No model", or other words.

The compare holds the case of each word. The `product` field never gives a
family: GitHub Copilot is a product, never a family. For Copilot code review
at Max, the field says that GitHub chooses the models. That names no model, so
its family is Not known. The
Copilot CLI entries say that the model is set in the tool or by an
organization setting. That names no model, so their family is Not known too.

- The builder is the job's own work type, from its `worker:<type>` label.
  The reviewer is the work type that the coordinator starts for the review:
  the first entry with the role `reviewer` that may get new work
  (`Get-SfStartWorkType`). The coordinator reads both from the registry at
  each run.
- At Review and at CI, the status comment adds one sentence to its reason.
  When both families are known and the same: "The builder and the reviewer
  are of one model family: Claude." When one of them is Not known: "Not
  known: whether the builder and the reviewer are of one model family." When
  both are known and different, it adds nothing. The sentence knows the
  same families as the rule, from one list (`Get-SfModelFamilyName`).
- The sentence is a fact for the owner. The guard does not read it, and no
  step waits for it.
- Not built: when the registry has a reviewer of another family than the
  builder, the coordinator gives the gaming question to that reviewer
  (SF-GAMING-ROUTE-1). Today the one reviewer answers it.

**How the coordinator routes a job** (SF-ROUTE-1, `Get-SfJobRouting`). The
step table routes a job at Ready that has no `worker:<type>` label. Routing
is tested code (`Select-SfWorkType`), never a model. Its facts:

- the scope: the one `scope:` label of the job ticket. A feature goes to no
  builder, and the job waits for the owner (section 4a). Routing then reads
  no other fact;
- the complexity: the one `complexity:` label of the job ticket;
- the risk: risky when the job ticket has a `risk:` label (`risk:risky`, or
  a `risk:<path>` label), or when a Paths entry is risky by the rule below
  (`Test-SfRouteEntryRisky`); else normal. A Paths entry can name a file or
  a folder, in one pair of backticks or not;
- a tool only the PC has, and a local suite run: the item's Needs line
  (section 4).

The setting `complexity` of main's settings file says, for each complexity,
the places where a builder may run (`runsOn`, with the words of the
registry's field `runsOn`). Routing leaves out each builder whose `runsOn`
is not in the list for the job's complexity. The defaults: a simple job may
go to the PC, a GitHub-hosted runner or Anthropic's cloud; a complex job
may go to the PC or Anthropic's cloud (settings version 8;
SF-ROUTE-BUILDER-HOST-1). A settings file of version 2 to 7 keeps the old
default of a complex job, the PC only. If
builders can take the job but none runs on an allowed place, the job waits
for the owner, and the reason names the places.

Before the places of the complexity, routing leaves out each builder that
cannot take a risky job: for a risky job, each builder whose `runsOn` is not
`pc` or `anthropic-cloud` (`Get-SfRiskyJobPlace`; Which builder takes a
risky job or a complex job, above). If no builder is left, the job waits for
the owner: "The job waits for the owner. A risky job runs only on the
owner's PC or in Anthropic's cloud. No work type there can take it."

A fact the coordinator cannot read is Not known, and the job waits for the
owner: no scope label or two, no complexity label or two, a label value
outside the fixed words, no item
file or two named, an item file that is not on the default branch, no Paths
or Needs line or two of one kind, a need outside the fixed words, or no
settings file. A Paths entry that is not a plain path is Not known too: a
character outside the ASCII letters, digits, `.`, `_`, `-` and `/` (a
pattern, a space, a quote, a backslash, a backtick left over, a look-alike
letter, a full-width slash), an empty segment, or a segment that ends in `.`
(`.`, `..`, `a.`). The classifier reads a path only as it is written, so a
form it cannot read never counts as "not risky" (review of SF-ROUTE-1).

**When a Paths entry is risky.** The factory cannot tell a file from a
folder, so the rule fails closed. The literal head of a risky pattern of
main's settings (both lists) is its segments before the first segment that
holds `*`, `?` or `[`. An entry is risky when any of these is true, with
case ignored:

1. the entry is on the pattern (`Test-SfRiskyPath`, the guard's classifier);
2. the entry with `/x` added is on the pattern;
3. the entry's segments are a prefix of the literal head: a folder above the
   risky path (`src` and `src/SoftwareFactory` for `src/**/external/**`);
4. the literal head's segments are a prefix of the entry, and the pattern
   goes on with a pattern character (`infra` and `infra/modules` for
   `infra/*.bicep`).

So with `src/**/external/**`, every entry under `src` is risky. A pattern
with no literal head (`**/secrets/**`, `*.pem`) makes every entry risky:
each such job goes to a builder on the PC or in Anthropic's cloud. That is
strict on purpose. The guard
still reads the real changed files at the merge.

**A pattern with `!`, `{`, `}` or a comma is refused (decided 2026-12-24 by
the owner; SF-RISKY-GLOB-1).** The factory has no rule that removes a path
(`!infra/**`) and no list in braces (`src/{a,b}/k.ps1`). It read each of
these characters as plain text, so a negation or a list in braces protected
no path that the owner meant. A plain name such as `infra,old` did protect a
real folder of that name. The settings reader now refuses the pattern, names it, and says
how to write it: one path pattern for each path (section 9). The other choice
was to support lists in braces. The owner chose the refusal, because it is
the safe choice. The refusal is for each list of path patterns in the
settings file, and for a file of each schema version. Settings version 10 has
the rule in its schema.

The floor of risky paths (section 5, Merging) counts for routing too, so
a job whose Paths line names `CLAUDE.md` or `.claude/agents` is risky: it
goes to a builder on the PC or in Anthropic's cloud. The floor patterns that start with `**/` (`**/CLAUDE.md`,
`**/AGENTS.md` and the others) have no literal head, so they count by
rules 1 and 2 only. By rule 4 they would make every job risky. A job that
names only a folder, and changes a
`CLAUDE.md` in it, is not risky for routing: it can go to a builder on a
GitHub-hosted runner. The guard still refuses its
merge without the security pass.

- On a chosen type, the step writes the `worker:<type>` label and then the
  status comment. The job stays at Ready, and the next step starts the
  builder as before. A run that stops after the label starts the builder on
  its next step; a run that stops before it routes again.
- In one run, a read after the label write that does not list that label is
  Not known: the run stops, so it never chooses a second type.
- A work type label that is on the job is never replaced, whoever set it: an
  owner's label wins over routing. The type of the label must still be able
  to take the job (The check of the work type label, below).
- No usable type: the job waits with the reason from `Select-SfWorkType`. It
  waits for the owner only when a type needs the owner's acceptance.
- A not-built type needs code, not the owner (section 14.7). If only
  not-built types can take the job, the reason says that the factory cannot
  build the job yet, and the job does not wait for the owner
  (SF-ROUTE-NOT-BUILT-1).

**The check of the work type label** (SF-ROUTE-PIN-1,
`Get-SfWorkTypeLabelAnswer`). At Ready, a job with a `worker:<type>` label
gets this check before its builder starts. The label rules of section 4 come
first: a label that does not count by who set it waits for the owner there,
with the reason of those rules. The check only stops a start. It never chooses
or replaces a type. In each case below
no builder starts, and the reason says the cause and what to do:

| Case | The job waits |
|---|---|
| The type is not in the registry, or it is not a builder. | for the owner |
| The type cannot take the job: the job has a need that is not in its `canDo`, or the job is risky and the type runs at a place that takes no risky job (`Get-SfRiskyJobPlace`). | for the owner |
| The type is not built. | not for the owner |
| Not known: the registry, or a fact that the check needs, cannot be read. | for the owner |
| The type is not proven and not accepted. It can also be off. | for the owner |
| The type is only off: it is built, it is proven or accepted, and it can take the job. | not for the owner |

The first case that is true gives the reason. A wait that is not for the
owner is the plain wait of routing. The coordinator checks the label again in
each run, so the job goes on by itself when the type is on, when the type is
built, or when the owner replaces the label. This matters because routing can
write the label itself, and the owner can set that type off and on while the
job waits. No owner can accept a not-built type (section 14.7), so that wait is
not for the owner, as in routing (SF-ROUTE-NOT-BUILT-1).

A job that waits for the owner has the label `factory:needs-owner`, and it
goes on only after the owner removes that label. So each of those reasons
gives the step for its cause, and then says to remove that label. A Not known
reason names each fact that could not be read, with the step for each.

The needs are the facts of routing: a `risk:` label or the Paths line, and the
Needs line. The coordinator reads the item file only when the `canDo` or the
place of the type leaves a need open. A type that can take every job, such as
the Claude Code builder on the PC, starts with no such read.

A type at its limit is not one of these cases: the job waits for a free place,
and it does not wait for the owner. The check runs at Ready only. If the owner
sets a type off after its builder started, the job goes on with that type. The
check does not read the setting `complexity` or the `scope:` label
(SF-ROUTE-PIN-PLACES-1).

### Where builders run by default (SF-BUILDER-HOST-1)

**The owner's decision of 2026-12-14** (section 12):

- A builder never runs on the owner's PC by default. The goal is that no
  worker of any role runs on the PC by default, and that the PC runs only
  the app (design rule 2). Since 2026-12-30 the owner's decision puts the
  Claude reviews in Anthropic's cloud (section 12). The sample
  `schemas/samples/work-types.json` holds the two cloud entries, set off. It
  still sets the PC reviewers on (SF-REVIEWERS-OFF-PC-1).
- The host of a builder is a choice for each target. Each of the three
  hosts below keeps the builder off the owner's own sign-in on the PC.
- **A builder never runs on a runner that runs the target's CI** (the
  owner's decision of 2026-12-14). Building and CI stay apart. A machine
  of the owner that builds is a builder-only machine, and it never runs
  CI.
- **A private target never depends on included GitHub Actions minutes**
  (the owner's decision of 2026-12-14). Other automation of the owner
  already uses that allowance.
- **For an owner with Claude, the default builder of every target, public
  or private, is the Claude cloud builder in Anthropic's cloud** (host 3;
  the owner's decision of 2026-12-14: one way, nothing special unless it
  is needed). The second choice is Claude Code in a GitHub Actions job of
  the target: the Claude Code GitHub Action builder. It signs in to Claude
  with the owner's plan. The owner runs `claude setup-token` once and keeps
  the result as the repository secret `CLAUDE_CODE_OAUTH_TOKEN`. This work
  type is not built (SF-ACTION-BUILDER-1).
- For an owner with GitHub Copilot, the builder is the Copilot cloud agent.
  On a public target it runs on a GitHub-hosted runner. On a private target
  it runs on the owner's builder-only pool of ephemeral single-use
  self-hosted runners (The GitHub Copilot path, below).
- A target with both tools runs both paths at the same time, each within
  its own plan's limit (section 7, The Claude path and the GitHub Copilot
  path).
- A PC builder is the fourth choice, and the owner turns it on. Before the
  owner turns one on, the bootstrap shows a plain warning: a PC builder
  runs with the owner's own GitHub sign-in and rights. The owner who turns
  one on reads section 5, The worker's token on the PC. The bootstrap does
  not show this warning yet (SF-BOOTSTRAP-PLAN-KEY-1).

**The three hosts** (the owner added the second and the third on
2026-12-14, for a private target; the owner set the defaults of a private
target later the same day):

| Host | When it is the default | What pays | The builder's GitHub identity |
|---|---|---|---|
| 1. A GitHub-hosted runner | The GitHub Copilot path of a public target. The second choice of the Claude path (the Claude Code GitHub Action builder) | Free in a public repository. Never a default for a private target | The Claude Code GitHub Action builder: the job's short-lived token (below). The Copilot cloud agent: its pull request and commits carry the owner's GitHub user, with Copilot as co-author (measured 2026-11-29 and 2026-12-14; SF-COPILOT-AGENT-1, SF-COPILOT-RUNNER-PROBE-1) |
| 2. A builder-only pool of the owner's ephemeral single-use self-hosted runners, never a CI runner | The GitHub Copilot path of a private target: the Copilot cloud agent on Ubuntu x64 runners of the pool | The owner's machines, and the starter's Azure resources. Measured on 2026-12-14: no billable minutes in two Copilot cloud agent runs (SF-COPILOT-RUNNER-PROBE-1) | The Copilot cloud agent: its pull request and commits carry the owner's GitHub user, with Copilot as co-author (measured 2026-12-14; SF-COPILOT-RUNNER-PROBE-1) |
| 3. Anthropic's cloud: the Claude cloud builder (SF-CLOUD-BUILDER-1) | The Claude path of every target, public or private | The owner's Claude plan. No GitHub Actions minutes | The owner's GitHub access through an Anthropic proxy (below) |

- GitHub's page says that each GitHub-hosted runner, except a single-CPU
  runner, is a new machine that GitHub hosts
  (https://docs.github.com/en/actions/concepts/runners/github-hosted-runners,
  read 2026-12-14). Whether GitHub reuses one for a second job, that page
  does not say.
- The bootstrap shows the hosts with their costs, and the owner chooses.
  Not built (SF-BOOTSTRAP-PLAN-KEY-1).
- In the registry, `runsOn` `github-hosted-runner` names host 1 and
  `anthropic-cloud` names host 3. Whether host 2 needs its own `runsOn`
  value is decided in SF-SETTINGS-BUILDER-RUNNER-1.

**Host 2, a builder-only pool of ephemeral single-use self-hosted runners**
(the owner's decision of 2026-12-14; each page read 2026-12-14):

- **What runs on it.** By default, the Copilot cloud agent of a private
  target. The Claude Code GitHub Action builder runs on it only when the
  owner chooses it for a private target, if the allowance of Anthropic's
  cloud is too small.
- **It is never shared with CI.** Its runner labels are used only by
  builder workflows and by `copilot-setup-steps.yml`, and no CI workflow
  names them. The settings file of the target names these labels. It has
  no such field yet, and this branch changes no schema
  (SF-SETTINGS-BUILDER-RUNNER-1).
- **One fresh machine for each job.** A small starter service makes one new
  Ubuntu x64 machine for each job. It registers the machine as a runner
  with a one-time registration token, and the runner takes one job. After
  the job, the runner removes itself and the starter deletes the machine.
  Which GitHub registration method gives a single-use runner is not verified
  here; the probe records it (SF-COPILOT-RUNNER-PROBE-1).
- **The only standing credential is the starter's.** It is kept in Azure Key
  Vault, and never on a builder machine. A builder machine gets only the
  one-time registration token and the job's own short-lived token. Which
  GitHub permission the starter needs is not verified. The starter is not
  built, and it needs the owner's go-ahead for Azure (SF-BUILDER-RUNNER-STARTER-1).
- **No Copilot sign-in on the machine.** Not verified: the probe checks
  that the machine holds no sign-in after the job (SF-COPILOT-RUNNER-PROBE-1).

The rules of the pool:

- GitHub's billing page lists self-hosted runners as usage that "remains
  free independently and does not reduce the included compute usage"
  (https://docs.github.com/en/billing/concepts/product-billing/github-actions).
- GitHub's page says that "self-hosted runners should almost never be used
  for public repositories on GitHub". They "can be persistently
  compromised by untrusted code in a workflow"
  (https://docs.github.com/en/actions/reference/security/secure-use).
- So the factory uses host 2 for a private target only.
- The machine holds no credential of the owner: no `gh` sign-in, no
  browser session, no key.
- A machine that builds never runs CI, and a CI runner never builds. A
  builder could leave a change on a reused machine, and the next CI run
  on that machine would then not prove the commit.
- A just-in-time runner performs "at most one job before being
  automatically removed" (the same page).
- That the Claude builder works on the pool is not measured
  (SF-SELF-HOSTED-BUILDER-SANDBOX-1). That the Copilot cloud agent works on
  it is measured in `factory-sandbox` on 2026-12-14 (SF-COPILOT-RUNNER-PROBE-1,
  Results so far): two jobs, each on one single-use Ubuntu 24.04 runner
  labelled for builders. The run timing showed no billable minutes, and
  each runner removed itself after its one job.
- **A builder machine needs the target's CI tools.** In the first run the
  machine had only the runner and git. The agent could not run the
  sandbox's Pester tests, because the machine had no `pwsh`, and it
  finished the job anyway. In the second run `copilot-setup-steps.yml`
  installed PowerShell, Pester and PSScriptAnalyzer at the CI versions, and
  the agent ran the tests. The install will write the builder setup from
  the target's CI files, and prove it with one trial job
  (SF-BUILDER-SETUP-FROM-CI-1).

**Considered and rejected: the Copilot cloud agent's custom environment.**
GitHub's page
(https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/customize-cloud-agent/create-a-custom-environment,
read 2026-12-14) says that "A custom environment is a Linux machine or
codespace running the Copilot host, `copilotd`", that it needs "the
prerelease version of Copilot CLI", and that "You are responsible for the
machine, its workspace and tools, and keeping the host running and up to
date." The owner rejected it on 2026-12-14 for three reasons:

- The machine runs all the time.
- The host is a prerelease.
- The machine holds a Copilot sign-in.

**Host 3, Anthropic's cloud** (https://code.claude.com/docs/en/security, read
2026-12-14):

- A cloud session runs in an isolated sandbox that Anthropic manages.
- "GitHub credentials are stored encrypted on Anthropic's servers" and
  never go into the session's sandbox. The sandbox holds "a short-lived
  credential scoped to that session". An Anthropic proxy attaches the
  GitHub credential on the server side.
- The proxy "rejects branch deletions and pushes of anything other than a
  branch". GitHub applies the branch rules "to the GitHub access you
  connected", and "A rule that access can bypass doesn't block a session's
  push".
- So the session acts with the owner's connected GitHub access. Measured:
  its comments carry the owner's GitHub user, with
  `performed_via_github_app: claude` (section 5, Where it runs).
- **Measured on 2026-12-15** (SF-ACTION-BUILDER-SANDBOX-1, probe 6): a
  session cannot change a setting, a rule or a secret of the target. One
  cloud scheduled task session ran in `factory-sandbox-public` (public).
  GitHub reported the owner's account with admin rights on that
  repository. But Anthropic's proxy answered each of these calls with HTTP
  403 and its own message ("not permitted through this proxy"): a new
  ruleset; a new environment and a change
  to one; the list of secrets, the secret public key and a secret write; a
  change to the repository settings; a read and a change of the Actions
  permissions; a new webhook; and a read of the Actions variables. The
  proxy allowed a read of the rulesets. Nothing was made, and a read from
  the PC after the run confirmed it.
- So the protection comes from Anthropic's proxy, not from GitHub
  permissions. The owner's account itself keeps admin rights. A later
  change of the proxy's rules can change this result, so the probe runs
  again before each release of the factory (SF-CLOUD-PROXY-RECHECK-1).

**The GitHub Copilot path** (the owner's direction of 2026-12-14; each page
read 2026-12-14):

- **The builder is the Copilot cloud agent. It is measured.** In
  `factory-sandbox` on 2026-11-29 it did one full job: a call from the PC
  started it, it opened a draft pull request that is linked to the job
  ticket, it finished in 3 minutes 32 seconds, and the independent review
  said SHIP (SF-COPILOT-AGENT-1, Results so far). Its CI runs waited for
  an approval (below).
- **Its compute uses the GitHub account's allowance.** "In the Copilot in
  the cloud experience, cloud and GitHub Actions compute draw on the same
  monthly GitHub account allowance, separate from AI credits"
  (https://docs.github.com/en/copilot/concepts/agents/coding-agent/about-coding-agent).
  GitHub charges Actions usage "to the repository owner, not the person who
  triggered the workflow runs"
  (https://docs.github.com/en/billing/concepts/product-billing/github-actions).
  A session also "uses one premium request per session, multiplied by the
  model's rate"
  (https://docs.github.com/en/copilot/concepts/billing/copilot-requests).
- **On a private target, it runs on host 2,** the
  owner's builder-only pool of ephemeral single-use self-hosted runners
  (Ubuntu x64), never on the CI runners. GitHub's page
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/coding-agent/customize-the-agent-environment)
  says:
  - The runner setting "applies only when Copilot runs on GitHub Actions",
    not to "sessions that run in a cloud sandbox".
  - "We recommend that you only use Copilot cloud agent with ephemeral,
    single-use runners that are not reused for multiple jobs." The page
    names ARC (Actions Runner Controller) and the GitHub Actions Runner
    Scale Set Client as the usual way. The file `copilot-setup-steps.yml`
    names the runners in `runs-on`.
  - "The firewall is not compatible with self-hosted runners." The owner
    disables the integrated firewall in the repository settings, and the
    runner allows the outbound hosts that the page names.
  - "Copilot cloud agent is only compatible with Ubuntu x64 and Windows
    64-bit runners." The pool uses Ubuntu x64.
- **Measured in `factory-sandbox` on 2026-12-14** (SF-COPILOT-RUNNER-PROBE-1,
  Results so far; the owner's GitHub sign-in made the assignment):
  - Two Copilot cloud agent jobs ran on single-use Ubuntu 24.04 runners
    labelled for builders.
  - The run timing showed no billable minutes for either run.
  - Each runner removed itself after its one job. The owner deleted both
    machines the same day.
  - The commits carry the owner's GitHub user, with Copilot as co-author,
    as on 2026-11-29.
  - The sandbox CI of each pull request ran on GitHub-hosted runners,
    never on the builder runner. Run 1: CI passed. Run 2: Lint passed, and
    the Pester tests and `CI result` failed on the same one test that the
    agent reported as failed. The job asked for a test of a file that
    exists only on another branch, so CI caught the job's own fault.
  - In run 1 the agent could not run the tests (no `pwsh` on the machine).
    In run 2 the setup installed the CI tools, and the agent ran them.
- That no sign-in stays on the machine, and which GitHub registration
  method gives a single-use runner, are not measured
  (SF-COPILOT-RUNNER-PROBE-1).
- **Open for a private target:**
  1. A job on one ephemeral runner of the pool is measured (above). Not
     measured: that no sign-in is left, and the registration method
     (SF-COPILOT-RUNNER-PROBE-1). The starter of the pool is not built
     (SF-BUILDER-RUNNER-STARTER-1). The builder setup from the target's CI
     files is not built (SF-BUILDER-SETUP-FROM-CI-1).
  2. Its CI. The CI runs of its pull request waited with
     `action_required`, because the repository setting "Require approval
     for workflow runs" for the Copilot cloud agent was on (measured,
     SF-COPILOT-AGENT-1). The owner switched it off in `factory-sandbox`
     (docs/owner-actions.md, Done). Each target needs the same setting.
  3. A start call that does not need the owner's sign-in on the PC. A
     workflow's `GITHUB_TOKEN` cannot make it (measured 2026-12-15,
     SF-COPILOT-AGENT-START-PROBE-1). The owner decided on 2026-12-15 that
     a factory workflow in the target makes it, with a fine-grained
     personal access token of the owner (How the Copilot cloud agent
     starts, below). It is built and not proven
     (SF-COPILOT-AGENT-START-NO-PC-1, SF-COPILOT-AGENT-START-TOKEN-PROBE-1).

**Why** (each page read 2026-12-14). Products that run an agent with no
person present run it in a place of the vendor, with an identity of its
own. An agent on a user's PC runs with that user's rights.

- The Copilot cloud agent: the risks page read does not say where it runs
  (the table above says a GitHub Actions job; the runner is not measured).
  It "can only push to a single
  branch", and it "cannot approve or merge a pull request". "GitHub
  restricts Copilot cloud agent's access to the internet"
  (https://docs.github.com/en/copilot/concepts/agents/coding-agent/risks-and-mitigations).
- The Claude Code GitHub Action: "The GitHub app receives only a
  short-lived token scoped specifically to the repository it's operating
  in". The same page says of a personal access token: "Do not use a
  personal access token". A static token "does not rotate between runs"
  (https://github.com/anthropics/claude-code-action/blob/main/docs/security.md).
- Renovate: the hosted app "does not keep the source code anywhere after
  jobs are completed". A self-hosted Renovate "runs under the same user
  context as the Renovate process itself"
  (https://docs.renovatebot.com/security-and-permissions/).
- Dependabot: not verified. No page about where its jobs run was read.

**The identity of a builder on a runner** (host 1 and host 2). It is one of
these two:

- `GITHUB_TOKEN`. "The `GITHUB_TOKEN` secret is a GitHub App installation
  access token". It "expires when the job finishes or after its effective
  maximum lifetime"
  (https://docs.github.com/en/actions/concepts/security/github_token).
  "events triggered by the `GITHUB_TOKEN` will not create a new workflow
  run" (same page), with some exceptions. So the push of a builder with
  `GITHUB_TOKEN` starts no CI run of the target.
- The token of the Claude GitHub App. With no `github_token` input, the
  Action "authenticates as the Claude GitHub App"
  (https://code.claude.com/docs/en/github-actions). The same page says to
  remove `GITHUB_TOKEN` from the Action so that CI runs on Claude's
  commits.

The builder never uses a personal access token. Which of the two the
builder uses, and how its push starts CI, is to prove
(SF-ACTION-BUILDER-1).

**What a builder on a runner can change.** The Claude GitHub App asks for
Administration, read, and for no Secrets and no Environments permission
(the table on https://code.claude.com/docs/en/github-actions). A change to
a ruleset needs Administration, write (section 5, The worker's token on the
PC, Measured). That such a builder cannot change a setting, a rule or a
secret of the target is NOT measured (SF-ACTION-BUILDER-SANDBOX-1). Three
facts make the probe needed:

- The same App asks for Actions, write, Workflows, write, and Repository
  hooks, write (same table). A builder can push a workflow.
- "Any user with write access to a repository can read every secret of
  that repository" (section 14.5). The builder holds
  `CLAUDE_CODE_OAUTH_TOKEN` in its own job. Claude's page says: "If you
  delete a secret, the credential it held stays valid"
  (https://code.claude.com/docs/en/github-actions, Uninstall, read
  2026-12-14). So a key that leaked needs a new key.
- The token "is tied to the subscription of the person who ran
  `claude setup-token`" (https://code.claude.com/docs/en/github-actions).

Until that probe passes, docs/owner-actions.md, action 14, still waits.

**What the Action needs before it runs** (same page, read 2026-12-14):

- With a `prompt` input it runs in automation mode, with no mention.
- It refuses a run when the actor of the event is a bot, unless the bot is
  in `allowed_bots`.
- On an issue event, the actor must have write access to the repository.
- The GitHub Actions coordinator writes as `github-actions[bot]` with
  `GITHUB_TOKEN` (section 14.5). Its label event then starts no workflow
  run (the `GITHUB_TOKEN` page above), and its actor is a bot. The cloud
  scheduled task coordinator writes with the owner's GitHub user through the
  Claude GitHub App (section 5, Where it runs). How the start record of
  each coordinator starts this builder is to prove (SF-ACTION-BUILDER-1).

**What it costs** (https://docs.github.com/en/billing/concepts/product-billing/github-actions,
read 2026-12-14):

- Standard GitHub-hosted runners are free in a public repository.
- Self-hosted runners are on the list of usage that "remains free
  independently and does not reduce the included compute usage". The
  owner's own machine and its power are the owner's cost. The starter of
  host 2 uses Azure resources of the owner (SF-BUILDER-RUNNER-STARTER-1).
- A Claude cloud session uses the owner's Claude plan and no GitHub Actions
  minutes (the Claude cloud builder runs in Anthropic's cloud, not on a
  runner; SF-CLOUD-BUILDER-1).
- GitHub Free includes $12 of compute each month for private
  repositories. At $0.006 a minute for a Linux 2-core runner, that is about
  2,000 minutes (the factory's own sum; the page gives no count of
  minutes).
- "If your account does not have a valid payment method on file, usage is
  blocked once you consume the included compute usage."
- The Claude Code GitHub Action uses GitHub Actions minutes. With an OAuth
  token, "runs use your Claude subscription instead of API billing"
  (https://code.claude.com/docs/en/github-actions).
- A Copilot cloud agent session "uses one premium request per session,
  multiplied by the model's rate"
  (https://docs.github.com/en/copilot/concepts/billing/copilot-requests).
  Its compute draws on the GitHub account's monthly allowance, as GitHub
  Actions compute does (The GitHub Copilot path, above). On host 2,
  two runs in `factory-sandbox` on 2026-12-14 showed no billable minutes
  in the run timing (SF-COPILOT-RUNNER-PROBE-1).

**What is not built, and where it is:**

- The Claude Code GitHub Action builder: its workflow, its start and its end
  record (SF-ACTION-BUILDER-1).
- The probe that a builder on a runner cannot change a setting, a rule or a
  secret (SF-ACTION-BUILDER-SANDBOX-1, probes 1 to 5). Probe 6, a builder in
  Anthropic's cloud, passed on 2026-12-15 (Host 3, above).
- The settings field for the labels of the owner's builder-only runner
  pool, which refuses a label that a CI workflow uses
  (SF-SETTINGS-BUILDER-RUNNER-1).
- A sandbox run of the builder on a builder-only single-use runner that
  holds no credential of the owner (SF-SELF-HOSTED-BUILDER-SANDBOX-1).
- The starter of host 2: one fresh machine for each job, with its
  credential in Azure Key Vault (SF-BUILDER-RUNNER-STARTER-1).
- The checks of the Copilot runner probe that are not measured yet: no
  sign-in left, and the registration method (SF-COPILOT-RUNNER-PROBE-1).
- The builder setup that the install writes from the target's CI files,
  with one trial job (SF-BUILDER-SETUP-FROM-CI-1).
- Both paths at the same time, each within its own plan's limit
  (SF-ROUTE-PATHS-1, SF-TOOL-PARITY-1).
- The proof of the start of the Copilot cloud agent with no PC: the
  workflow and the token are built, and no sandbox run is measured
  (SF-COPILOT-AGENT-START-TOKEN-PROBE-1, SF-COPILOT-AGENT-START-NO-PC-1).
- The bootstrap: the PC builders off by default, the warning, and the
  step for the secret `CLAUDE_CODE_OAUTH_TOKEN` (SF-BOOTSTRAP-PLAN-KEY-1).
- The readiness line Worker admin rights only while a PC work type of any
  role is on (SF-WORKER-ADMIN-PC-ONLY-1).
- The reviewers. The Claude reviews run in Anthropic's cloud (decided
  2026-12-30, section 12). A new install sets the Claude cloud reviewer and
  the Claude cloud security reviewer on (The starter set, below). Their
  scripts and prompts are built, and no sandbox run measured them
  (SF-CLOUD-REVIEWERS-1). The samples still set the PC reviewers on
  (SF-REVIEWERS-OFF-PC-1). A reviewer on a runner is to prove
  (SF-CLAUDE-ACTION-REVIEWER-1).
- The Claude cloud builder in Anthropic's cloud is host 3. It is built and
  ran in the sandbox; it is not proven end to end (SF-CLOUD-BUILDER-1).

### How a worker starts (SF-WORKTYPE-SCRIPTS-1)

The coordinator starts a worker with a start record on the job ticket
(section 4). The coordinator runs no script: a coordinator in the cloud
cannot run a script on the owner's PC (section 5, How the coordinator reads
a job). So each place where a work type runs needs a part that notices the
start record and runs the start script there. This section says what that
part is for each place. The part for Anthropic's cloud is built, and it ran
once in `factory-sandbox` (SF-WORKER-START-CLOUD-1). It is not proven end
to end (SF-FLOWS-1). The part for the owner's PC is built and tested
(SF-WORKER-START-PC-1). No run of it with nothing pressed is measured
(SF-PC-DESKTOP-TASK-RUN-1). The part for a GitHub-hosted runner
(SF-WORKER-START-GITHUB-1) is not built. The contract, the check and the
readiness line below are built, and the bootstrap writes the scripts (Where the scripts come from, below).

**The owner's decisions of 2026-11-30.** The owner said, on 2026-11-30:

- "the goal is total automation so why would I press something"
- "local coding is fine. its a choice"
- "make sure you are using AI based tasks. that's all. no windows task
  scheduler junk"
- "as this could be on a mac for example"

What these decide:

- The start of every worker is automatic. The owner presses nothing to
  start a worker, in any place.
- A work type on the PC is a valid choice. The bootstrap's catalogue keeps
  its PC work types. Since 2026-12-14 the decision is that they are off by
  default, and that the owner turns one on (Where builders run by default,
  above). The catalogue sets them off since 2026-12-16 (The starter set,
  below).
- The PC is the owner's computer. It runs Windows or macOS. The `runsOn`
  value stays `pc`, so no schema changes.
- No part of the factory uses Windows Task Scheduler. A part that starts on
  a schedule is a scheduled task of Claude.
- A Claude cloud worker starts by the GitHub trigger on issue events, not by
  the API trigger (SF-CLOUD-WORKER-START-DECISION-1).
- Until 2026-12-15 the part on the PC made the call that starts the Copilot
  cloud agent, with `gh` as the owner (choice A of
  SF-COPILOT-AGENT-START-DECISION-1). Since 2026-12-14 the default must not need the PC (Where builders run by
  default, above). The owner decided on 2026-12-15 that a factory workflow
  in the target makes the call, with a fine-grained personal access token
  that the owner makes (How the Copilot cloud agent starts, below;
  SF-COPILOT-AGENT-START-NO-PC-1). Choice A stays only as an opt-in for an
  owner who turns a PC work type on.

An earlier text of this section read the first quote as a decision against
PC work types in the catalogue. That reading was wrong. SF-PC-CHOICE-1
corrected it and withdrew its item, SF-NO-PC-DEFAULT-1.

**Decided by the maintainer, not by the owner (2026-11-30,
SF-PC-WORKERS-DECISION-1).** The owner leaves the technical design to the
maintainer. One local scheduled task of Claude Code Desktop starts the PC
workers. Its fixed prompt runs one command of the factory module. The
owner's PC, below, says how, and why this is not the coordinator that
section 5 rejects.

**The rules for every place.**

- The start record is the only start signal that holds the job's details.
  A cloud scheduled task prompt, a workflow file and a script hold none.
- The part that runs a script chooses the start record by its author, with
  the coordinator's trusted sources (`Test-SfTrustedCommentAuthor`). Anybody
  can comment on a job ticket.
- Before a start, that part reads the job ticket fresh. It starts nothing
  for a start record that has its end record. It starts nothing while the
  worker of that kind, round and start commit runs in its place (CLAUDE.md
  hard rule 3).
- A script runs from a checkout of the default branch, never from the job
  branch: a builder writes the job branch.
- A script path is a `.ps1` file under `.factory/`. That folder is on the
  floor of risky paths (section 5), so each change to a script gets the
  security pass.
- No script waits for a keyboard (hard rule 6). A script the factory writes
  makes each call that leaves the process through the factory module, in
  the boundary folder (hard rule 2).
- The coordinator reads the state of a worker only from the start record
  and the end record on GitHub (hard rule 3). A script result is never the
  state of a job.
- If the start script answers `refused` or `failed`, the part that ran it
  writes the end record with `failed`. If its answer is Not known, that
  part writes nothing: the worker's time limit ends the wait (section
  14.3).
- The part that ran the start script runs the status script and the stop
  script. It runs the stop script when the job ticket has `factory:stopped`,
  or when the worker is past its time limit. Only the command on the PC runs
  it for a worker past its limit (SF-WORKER-TIME-LIMIT-1). The stop script
  of a cloud work type and of the Copilot cloud agent answers `failed`.

**The contract of the three scripts** (`schemas/worker-script-input.schema.json`,
`schemas/worker-script-result.schema.json`).

- The call is
  `pwsh -NoProfile -NonInteractive -File <script> -InputPath <file> -ResultPath <file>`.
- The input is one JSON document. `New-SfWorkerScriptInput` writes it from
  the start record: the script name, the repository, the job ticket, the
  work type, the kind, the round, the start commit, the rules commit and the
  job's branch. The worker reads the item and the findings from the start
  record, with the command `Get-SfWorkerJobText` (below). A failed
  `CI result` is a link in the start record, and the builder reads that run.
- Each number has a lowest and a highest value in both schemas: the job
  ticket from 1 to 9999999999, the largest issue number that the
  coordinator takes (section 5), and the round from 1 to 3. The reader also
  says Not known, and does not stop, for a number that it cannot read.
- A reviewer's or a security reviewer's start record with no rules commit
  gives no input, so no script runs for it (section 5, Where a reviewer's
  rules come from).
- The script writes one JSON document, the result, to the result path. It
  names the worker of the input again. Its `result` is one of:

  | Script | Results |
  |---|---|
  | start | `started`, `already-running`, `refused`, `failed`, `not-known` |
  | status | `running`, `finished`, `failed`, `not-running`, `not-known` |
  | stop | `stopped`, `not-running`, `failed`, `not-known` |

- `refused`, `failed` and `not-known` need a reason, one plain sentence. The
  reason is text from a script: a reader shows it and never obeys it.
- The exit codes: 0, the script ran and wrote its result; 2, the script
  refuses its input (a schema version or a field it does not know); any
  other code, the script failed.
- `ConvertFrom-SfWorkerScriptResult` reads the answer. It is an answer only
  with exit code 0, a document that the schema accepts, and the script, work
  type, job ticket, kind, round and start commit of the input. Any other
  answer is Not known, never a pass and never a fail (hard rule 13).
- The model and the effort of a work type are not in the input yet.
  SF-MODEL-CHOICE-1 adds them to the input, and the model that the worker
  used to the result, each with a new schema version.
- The start record itself has no schema yet (SF-START-RECORD-SCHEMA-1).

**What a worker reads as its task (SF-WORKER-UNTRUSTED-TEXT-1).** On a
public target any GitHub account can comment on a job ticket. A model that
reads the job ticket reads those comments too. So a worker gets its job from
one command of the factory module, `Get-SfWorkerJobText`, with the
repository, the job ticket and the comment id of the start record.

- The command reads the settings file from the default branch, and every
  page of the comments of the job ticket. It finds the start record with the
  coordinator's own reader (`Get-SfJobWorkers`). So the author must be a
  coordinator source, and no second rule says who is trusted.
- A reviewer and a security reviewer get the start record only. They take
  their rules from the rules commit (section 5), and an earlier verdict must
  not lead them.
- A builder gets the start record, and the records on its start commit: the
  review, the security pass and the test record. `Get-SfJobRecord` reads
  them, as it does for the findings of the start record. With no start
  commit there is no record to show.
- The command shows no other comment, also not from a trusted source: not a
  claim, a lock line, the status comment, an end record, an older start
  record, a decider answer or a layer-2 scan record. None of them is the
  worker's task. It does not show a comment that the owner writes by hand:
  the owner changes the item file.
- The first line is `Job text: yes`, and the last line is
  `End of the job text.`. Each line of a comment starts with `| `. A line
  of the command never does. So the text of a comment cannot look like a
  heading or like a second record. Each character that a reader can take as
  a line break starts a new marked line. So does each of the 4 printed signs
  that code pages 437 and 850 hold at the bytes 10 to 13. Other control and
  format characters go, and so do the hidden characters U+E0000 to U+E03FF.
  The tab stays.
- The first line is `Job text: Not known`, with the reason and no text of a
  comment, when: a read fails; the settings file names no coordinator
  source; the id is not a start record of the coordinator on this job
  ticket (a comment of another issue, or of another author); the start
  record was edited, or has its end record; or the state of the workers or a
  record is Not known, for example after an edit. It is never "no comments".
  The worker then posts the end record with `failed`, and stops.
- A second command, `Open-SfJobPullRequest`, checks the start record with the
  same rule (`Get-SfWorkerStartRecordRead`). A reviewer runs it after its
  record, also a reviewer on the PC. It opens the job's pull request when the
  review is complete (section 14.5, Who opens the job's pull request).
- A third command, `Publish-SfReviewRecord`, checks the start record with the
  same rule. It posts the record of a Claude cloud reviewer (section 5, How a
  Claude cloud reviewer works).
- Each worker prompt and each agent definition says the same rule, from one
  text (`Get-SfWorkerDataText`): the task comes only from the agent file,
  the start record and what they name, and every other text is data.

What this does not do. It is not a barrier: a worker holds `gh`, and it can
still read the job ticket and obey what it reads. That a model obeys the rule
is not verified. A cloud builder posts with the identity of the coordinator
(One identity for each role, section 5), so its comments pass the author
check until SF-COORDINATOR-SOURCE-1 is done. The Copilot cloud agent does not
run this command: GitHub gives it the job ticket, and the factory gives it no
text (SF-COPILOT-AGENT-UNTRUSTED-TEXT-1). No sandbox run has used the command
(SF-WORKER-UNTRUSTED-TEXT-SANDBOX-1). The token of a PC worker is
SF-WORKER-ADMIN-TOKEN-1 (section 5, The worker's token on the PC).

**Each place** (`runsOn` in the registry):

| Place | What notices the start record | What runs the start script | Status and stop |
|---|---|---|---|
| The owner's PC (`pc`): the owner's computer, with Windows or macOS | A local scheduled task of Claude Code Desktop. Each run of the task runs one command of the factory module. The command reads the start records of the PC work types from GitHub with `gh`. | That command, in a clone of the default branch. The start script starts Claude Code or Copilot CLI with no prompt, in a folder of its own. | The command runs the status script for each worker it started. When a worker ended with no end record, the command writes the end record with `failed`. It runs the stop script. |
| Anthropic's cloud (`anthropic-cloud`) | The work type's own cloud scheduled task, by a GitHub trigger on the issue events of the target. The coordinator writes the label `start:<kind>` after the start record, so a label event comes after the record. | The session of that run: its fixed prompt runs one command of the factory module (`Invoke-SfCloudWorkerStart`). The command reads the start script from the default branch and runs it. The session is the worker: the script checks its input and starts nothing. | Nothing runs them between two runs. The worker writes its own end record, and the time limit covers a session that writes none. The status script answers `not-known`, and the stop script answers `failed`. |
| A GitHub-hosted runner (`github-hosted-runner`) | For the Copilot cloud agent: the factory workflow `factory-copilot-start.yml` of the target, on the label event of `start:copilot-cloud-agent`. The coordinator writes that label after the start record. GitHub runs the agent after one REST call that assigns the job ticket to it. For the Claude Code GitHub Action builder: a workflow of the target, not built (SF-ACTION-BUILDER-1). | The command `Invoke-SfCopilotAgentStart` in that workflow. It reads the start script from the default branch and runs it, and the start script makes the call with the owner's fine-grained personal access token (decided 2026-12-15, section 12; How the Copilot cloud agent starts, below). Not proven (SF-COPILOT-AGENT-START-TOKEN-PROBE-1). | Nothing runs them yet. The status script answers `not-known`, and the stop script answers `failed`. Reading GitHub's own events of the agent, and the end record from them, are SF-WORKER-START-GITHUB-1. |
| The owner's own session (`owner-session`) | No start record: the owner starts the layer-2 scan and the release security scan. | No script runs. | Not needed. |
| The Azure Functions app (`azure-functions`) | Not built. | | |

A coordinator and a decider get no start record either. The registry still
names three script paths for each entry, and nothing runs them for these
roles (SF-WORKTYPE-SCRIPTS-ROLES-1).

**Where the scripts come from (SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1).** The
bootstrap writes the scripts into the target, in its one pull request
(section 13, step 5).

- The catalogue names the template of each script. The script path
  `.factory/work-types/<key>/<name>.ps1` of a catalogue entry has its
  template at `Templates/bootstrap/work-types/<key>/<name>.ps1` in the
  factory (`Get-SfWorkTypeScriptTemplateName`). A new catalogue entry
  needs its entry and its template files, and no code. The registry
  schema does not change.
- The bootstrap writes the three scripts of each work type that is on and
  fills a role with a start record: the entries that the script check
  reads. A coordinator, a decider and a scan get none.
- It writes a script only for an entry that the catalogue has, only at
  the path that the catalogue names, and only when the factory has its
  template. A path that the owner changed in the target's own registry is
  never written.
- It never changes a script that the target has. When the text is not the
  template's, Your actions says so.
- The scripts of the Copilot cloud agent keep the gate of the Copilot
  start: they go into the pull request only with the workflow
  `factory-copilot-start.yml` (How the Copilot cloud agent starts, below).
- Today the factory has the templates of the Claude Code and GitHub
  Copilot CLI builders on the PC, the Claude cloud builder, the two Claude
  cloud reviewers and the Copilot cloud agent. The templates of the reviewers
  on the PC come from their own item (SF-REVIEWER-RULES-CHECKOUT-1). Until
  then, the script check names those scripts as missing when the owner sets
  such a reviewer on.
- A template makes no call that leaves the process. The work is in the
  module, behind its boundary folder (hard rule 2).
  `tests/unit/Boundary.Tests.ps1` reads each template.

**The starter set (SF-WORKTYPE-STARTER-SET-1, 2026-12-16).** A new
install sets on only the starter set of work types. The starter set is the
set of the first end-to-end run (SF-FIRST-RUN-LIST-1, the owner's decision
of 2026-12-16 in section 14.5). The catalogue holds it: an entry that is on
in the catalogue is in the starter set, and every other entry is off.

| Work type (key) | Role | Proof | Its scripts in the factory |
|---|---|---|---|
| GitHub Actions coordinator (`github-actions-coordinator`) | coordinator | to prove; probes measured it (SF-ACTIONS-HOST-1) | None needed: a coordinator gets no start record |
| GitHub Actions decider workflow (`decider-workflow`) | decider | to prove; no run (SF-DECIDER-SANDBOX-1) | None needed: a decider gets no start record |
| Claude cloud builder (`claude-cloud-builder`) | builder | to prove; it ran in the sandbox (SF-CLOUD-BUILDER-1) | All three |
| Claude cloud reviewer (`claude-cloud-reviewer`) | reviewer | to prove; no probe | All three (SF-CLOUD-REVIEWERS-1) |
| Claude cloud security reviewer (`claude-cloud-security-reviewer`) | security reviewer | to prove; no probe | All three (SF-CLOUD-REVIEWERS-1) |
| Claude Security release scan (`claude-security-release-scan`) | release security scan | proven | None needed: the owner runs it in his own session |

- The release security scan is not part of a job's way to a merge. It is
  in the starter set because the role check of the bootstrap needs one
  (section 13, step 3).
- The merge call of the first run is the owner's merge command (section
  12). The merge workflow comes after the first run.
- The decider workflow is on, and it gets no work until the owner accepts
  it: no probe measured it, so the `-Tools` choice does not accept it. Until
  then the coordinator asks nothing, no model starts, and each new job waits
  for the owner, also with all its job facts on labels. The owner accepts it
  after docs/owner-actions.md, action 16. The role check still does not
  require a decider: a job that has none waits, and nothing is lost
  (decided 2026-12-28, SF-DECIDER-WORKFLOW-1; section 13, step 3).
- The bootstrap writes the scripts of the Claude cloud builder and of the
  two Claude cloud reviewers. Your actions names a missing script, and says
  when the factory has no template of it. A work type with no start script
  starts no worker (How a worker starts, above).
- The `-Tools` choice accepts only an entry of the starter set that a
  sandbox probe measured: the GitHub Actions coordinator and the Claude
  cloud builder. The owner accepts each Claude cloud reviewer, and the
  decider workflow, with `-AcceptUnproven`. Before this item, `-Tools claude` set the cloud
  scheduled task coordinator on, and it won over the GitHub Actions
  coordinator by the catalogue's order.
- The owner adds a work type outside the starter set with
  `-AcceptUnproven <key>`, for example the Copilot cloud agent. The
  GitHub Copilot set gets its own starter set after its own run
  (SF-WORKTYPE-STARTER-SET-COPILOT-1).
- No catalogue entry that gets a start record says proven while the
  factory has no template of one of its scripts. So the Claude reviewer
  and the Claude security reviewer on the PC are to prove. No run of them
  is recorded either (SF-ARCH-REVIEW-1, finding 11).
- `tests/unit/StarterSet.Tests.ps1` holds each rule. Its list of scripts
  with no template is empty since SF-CLOUD-REVIEWERS-1, so it fails when a
  script of the starter set has no template.
- The first end-to-end run of SF-FLOWS-1 uses only the starter set. That
  run is the proof of the set, and it is not done.

**The test tools of a cloud worker (SF-CLOUD-TEST-TOOLS-1).** The proxy of
the "Default" cloud environment refuses `www.powershellgallery.com` and
`www.nuget.org/api/v2` (measured 2026-12-04). So a cloud worker cannot
install Pester or PSScriptAnalyzer with `Install-Module`. One cloud probe
run on 2026-12-04 measured two addresses that answer: the Pester file of
api.nuget.org, and a release file of PSScriptAnalyzer on github.com. The
owner chose this route because it changes no network setting.

- A cloud worker whose task runs Pester or PSScriptAnalyzer gets them in
  one step of its fixed prompt (`src/routines/cloud-worker.prompt.md`),
  before it does the task.
- The step downloads two pinned files, at the versions that CI pins:
  Pester from the flat container of api.nuget.org, and PSScriptAnalyzer
  from its release on github.com. It never uses another address or
  another version.
- It checks the SHA256 hash of each file before it extracts the file. Only
  the prompt holds the two addresses, the versions and the two hash
  values. `src/routines/README.md` says the source of each value.
- Each file is a zip file. The step extracts each one into a new empty
  folder in the module folder of the current user,
  `$HOME/.local/share/powershell/Modules`, which is on `PSModulePath` by
  default on Linux (about_PSModulePath, read 2026-12-04). The Pester file
  holds the module in its `tools` folder, so the step moves that folder's
  files into the version folder of Pester (measured on the PC,
  2026-12-04).
- The step then imports both modules at the pinned versions. That import
  is the check that the step worked.
- If a command of the step fails, the worker runs no test that needs the
  two modules. It never says that they passed: unknown stays unknown (hard
  rule 13). CI still runs the tests, after the review.
- A builder runs the tests of the target before it pushes, after its last
  change: every test that it can run. While it works, it runs only the
  tests of the parts that it changes (SF-CI-AFTER-REVIEW-1). If a test fails, the builder tries
  to fix it and runs the tests again. The sandbox run of
  SF-WORKER-START-CLOUD-1 (2026-12-04) pushed code that no test had read;
  this step is the fix.
- Then the builder always pushes, also when a test still fails, and its
  end record says `finished`. It never keeps its commits back. This prompt
  is for a builder only: a start record of another kind gets the end record
  with `failed`. A reviewer has its own prompt, and it never pushes (section
  5, How a Claude cloud reviewer works).
- Why the builder pushes a failed test: an end record `failed` from the
  head that the builder started on makes the job wait for the owner
  (`Get-SfNextStep`, Building: "The builder stopped with an error.").
  The commits then stay only in the cloud session, and the round loop
  does not run. The review or, after it, CI sends a red head back to a
  builder (the step table, section 5).
- What the job does after the builder ends, for each test line:
  - `Tests: passed.` or `Tests: not run.`: the coordinator starts the
    reviewers. CI runs after the review, or on the push when the pull request
    is open already. CI and the review decide, as for any push.
  - `Tests: failed.`: CI fails on the head when it runs. If the coordinator reads that
    failed `CI result` at Building, it starts a builder again, in the same
    round, with the failing test, and no reviewer starts. If CI has no
    result yet, the coordinator starts the reviewers. Then the failed
    `CI result` sends the job back to a builder at CI, or a fix verdict
    does at Review. The review does not wait for CI (section 14.5; decided
    2026-12-31, SF-REVIEW-AFTER-CI-1). A CI failure keeps the round, and no limit stops the loop yet
    (SF-CI-FAIL-LIMIT-1).
- The second line of every end record of a cloud worker says what the
  tests did: `Tests: passed.` with the command, `Tests: failed.` with the
  names of the tests, or `Tests: not run.` with the tests and the reason.
  `Tests: passed.` is only for a run of every test after the last change.
  The coordinator reads only the first line (`ConvertFrom-SfWorkerEndRecord`),
  so the second line moves no job. It is for the owner. The guard still
  takes the test result only from `CI result` (hard rule 12).
- That this works in a live cloud run is to prove (SF-CLOUD-TEST-TOOLS-1).
  The probe read an older PSScriptAnalyzer file from the same address
  pattern. The file of the pinned version is not measured through the proxy
  of the "Default" cloud environment. A build session in another cloud
  environment, which allows the package registries, ran the lines of the
  step on 2026-12-16, and both modules loaded (the item says more).

**The owner's PC.** This part runs only when a PC work type is on. Since
2026-12-14 the decision is that none is on by default (Where builders run
by default, above). The PC is the owner's computer, with Windows or macOS
(decided 2026-11-30, above). The part that starts the PC workers uses
nothing that only one of them has: no Windows Task Scheduler, no launchd,
no registry key and no path of one system. It needs PowerShell 7 (`pwsh`),
`gh`, the factory module and the Claude Desktop app. git clones over https
with the sign-in of `gh` (`gh auth setup-git`). The `claude` command and
the `copilot` command must be on PATH and signed in, for the work types
that run them. The scripts of a work
type are `.ps1` files that `pwsh` runs. Every run on a PC so far was on
Windows 11. No run on macOS is measured (SF-WORKER-START-PC-MAC-1).

One local scheduled task of Claude Code Desktop starts the PC workers
(decided 2026-11-30 by the maintainer, not by the owner;
SF-PC-WORKERS-DECISION-1). It is built (SF-WORKER-START-PC-1). How the PC
command works, below, says what it does and what is measured.

- The owner makes the task once, in the Claude app, with the exact prompt
  that the bootstrap gives in Your actions (section 13). After that, the
  owner presses nothing.
- The prompt is fixed and holds no job details. It tells Claude to run one
  command of the factory module and to report what the command printed.
- The command is tested code. It reads the start records, chooses them by
  their author, and runs the start, status and stop scripts. The model
  decides nothing about a job.

What the Desktop scheduled tasks page says
(https://code.claude.com/docs/en/desktop-scheduled-tasks.md, read
2026-11-30):

- A local task "only fires while the app is open and your computer is
  awake". "If your computer sleeps through a scheduled time, the run is
  skipped."
- When the app starts or the computer wakes, Desktop starts "exactly one
  catch-up run for the most recently missed time".
- "Desktop checks the schedule every minute while the app is open". Each
  task gets "a small delay of a few minutes after the scheduled time".
- The shortest interval is "1 minute when Claude sets it, 1 hour in the
  forms". The form "rejects an expression that runs more often than once per
  hour". A task that the owner asks Claude to make in a Desktop session
  "isn't held to the once-per-hour limit".
- The list of past runs can show a skipped run because "the previous run was
  still in progress".
- A run can stop at a permission prompt. The page says to click Run now
  after the task is made, and to select "always allow" for each prompt. The
  owner does this once, as part of making the task.
- Local scheduled tasks need Claude Desktop 1.1.5368 or later.
- The page names no operating system. The Desktop page lists a macOS
  download, a Windows download and a Linux download in beta
  (https://code.claude.com/docs/en/desktop.md, read 2026-11-30, the first
  100000 characters). That a local scheduled task runs on macOS is not
  measured.
- Neither page says that the app opens by itself when the owner signs in to
  the computer. Not verified.

Read again on 2026-12-05 (SF-WORKER-START-PC-1), the same page:

- The steps of the form: in the Code tab, select Scheduled, then New task.
  Enter a Name and the instructions. Under Advanced settings, on the
  General tab, turn on Only on this computer. Select a Local folder. In
  the Trigger card, select a preset such as Hourly. Select Create. The page
  also describes two other forms that some versions of the app show.
- Each task has its own permission mode. Allow rules from
  `~/.claude/settings.json` also apply to the sessions of a task.
- A skipped run can also say that "other scheduled tasks were already
  running".
- The prompt is stored in `~/.claude/scheduled-tasks/<task-name>/SKILL.md`.
- The setting Keep computer awake stops idle sleep. Closing the lid still
  puts a laptop to sleep.
- The page does not say how long one run can go on, or whether a process
  that a run starts goes on after the run ends. Not verified
  (SF-PC-DESKTOP-TASK-RUN-1).

What that means for a PC job:

- With an hourly task from the form, a start record waits up to one hour,
  plus the delay of a few minutes. A status read and a stop wait as long.
- With a task that Claude made at a shorter interval, the wait is that
  interval. Each run is a new session on the owner's plan. The Your
  actions line names Hourly, the shortest preset of the form. What one run
  uses is not measured (SF-PC-DESKTOP-TASK-RUN-1).
- While the app is closed, or the PC sleeps or is off, no run starts. A
  start record for a PC work type then starts nothing, and the job waits
  (design rule 2). The time limit then reads the worker as failed (section
  14.3). The catalogue gives one day, so a start record from the evening
  before still starts in the morning. After a longer time with the PC off,
  the command starts nothing for it, and the job waits for the owner. The
  sandbox proof is part of SF-FLOWS-1.
- Whether a worker that the command started still runs after the session of
  that run ends is not verified (SF-PC-DESKTOP-TASK-RUN-1). Measured on
  Windows 11 on 2026-12-05: a worker that a pwsh script starts with
  UseShellExecute set to true goes on after that script ends.

Why this is not the PC coordinator that section 5 rejects. The owner
rejected a script on the PC as coordinator: "the PC must not be needed".
This task is not a coordinator. It moves no job, writes no label and merges
nothing. It only runs the scripts of the PC work types for start records
that the coordinator wrote. The coordinator stays in the cloud. With the PC
off, the cloud work types still start, finish and merge, and only the jobs
of PC work types wait.

- Claude Code runs with no prompt as `claude -p`. It exits with code 0 on
  success and with another code when the run fails. Without `--bare`, it
  loads the hooks, the skills and `CLAUDE.md` of its working folder, and
  shows no workspace trust dialog
  (https://code.claude.com/docs/en/headless.md, read 2026-11-30). So the
  start folder decides the rules, as section 5 says for a reviewer.
- The bootstrap's catalogue has a Claude reviewer and a Claude security
  reviewer that run on the PC. Both are off since SF-WORKTYPE-STARTER-SET-1.
  Their start script makes the checkout of the rules commit
  (SF-REVIEWER-RULES-CHECKOUT-1, not built).
- Copilot CLI built one job with no prompt on the PC, with `copilot -p`.
  The call allowed every tool except `git push`, `gh` and `curl` (measured,
  SF-COPILOT-CLI-1).
- A PC worker writes with `gh` as the owner, with no GitHub App. A
  builder's end record from an owner counts. A reviewer's record counts
  only from a trusted source of its kind, and the bootstrap names the
  owner's login through the Claude GitHub App there (section 13). So a PC
  reviewer's verdict does not count with those settings. The PC command
  then starts no PC reviewer, and its report says why. The install's report
  and the readiness check say it too (section 5, Where each reviewer posts
  from).
- The command makes one pass and ends, with a time limit. The factory makes
  no process of its own that is always on: the Claude Desktop app is the
  part that stays open.

**How the PC command works** (built, SF-WORKER-START-PC-1). The fixed
prompt is `src/SoftwareFactory/Templates/pc-worker-task.prompt.md`. It runs
`Invoke-SfPcWorkerRun -Repository <owner>/<repo>` once, with a time limit of
10 minutes, and reports the lines that the command prints.

- The command reads the settings file, the registry, the pause and the
  login of `gh`. Then it reads the open job tickets and their comments.
- It acts only on a start record of a PC work type that has no end record.
  A start record counts only from the coordinator's trusted source, as for
  the cloud (`Get-SfJobWorkers`).
- A PC start has no worker id on GitHub. So the command posts a claim line
  first, as the cloud part does, waits 10 seconds and reads the comments
  again. Only the lowest claim starts the worker. A claim counts only from
  an author that `Test-SfWorkerEndAuthor` accepts for that kind of worker.
  For 15 minutes after a claim, the command does not read the status of
  that worker: the start can still go on.
- No start while the factory is paused. Status and stop still run.
- The sign-in of the tool (built, SF-PC-TOOL-SIGNIN-1). Before the claim,
  the command asks the tool of the work type if it is signed in. The field
  `needs` of the registry entry names the tool. The command asks each tool
  once in a run, and only when a start comes to that point.
  - `claude`: the command runs `claude auth status --json` and reads the
    field `loggedIn`. Measured with Claude Code 2.1.319: the job ticket 41
    run on 2026-12-05 read `false`, and a run on 2026-12-08 read `true` with
    exit code 0. `claude auth status --help` says that JSON is the default
    output (read 2026-12-08).
  - `loggedIn` false: the command posts no claim, makes no clone and runs
    no start script. The line for a builder says "The claude command on this PC is not
    signed in. Sign in, and the next run starts the builder."
  - A read that fails, that does not end in 30 seconds, or that gives no
    `loggedIn` true or false is Not known. `loggedIn` true with an exit code
    that is not 0 is Not known too. Not known starts nothing (hard rule 13).
  - The read runs with no window and an empty standard input. Its output
    also holds the account's email and organization. The command reads only
    `loggedIn`, and keeps and shows nothing else.
  - The read and the worker run one path: what PowerShell finds first for
    the name, from `Resolve-SfPcToolProgram`. That is also what the wrapper
    of a worker ran before this check.
    - A program file: the read and the worker run it.
    - A PowerShell script (an npm install puts `claude.ps1` beside
      `claude.cmd`, and PowerShell finds the script first): its own path,
      never a program file of that name later on PATH, which can be another
      install. The read runs `pwsh -NoProfile -NonInteractive -File` with
      the script. The worker's wrapper runs the script by its path.
    - A batch file (`.cmd` or `.bat`): the command stops the start before
      the claim (see the next bullet). A batch file cuts its arguments at
      the first line break, and the brief has many lines (measured by the
      re-review of 2026-12-08 with planted files: a `.cmd` file got only the
      first line). The worker start also answers `failed` for a batch file,
      as a second check.
    - A function, an alias or a cmdlet of that name, or no command: the
      command stops the start before the claim (see the next bullet). The
      worker start also answers `failed`, as a second check.
  - Before the claim, the command finds what runs for the tool, once in a
    run for each tool, for both `claude` and `copilot` (review round 3). A
    batch file, or a function, an alias, a cmdlet or no command, posts no
    claim, makes no clone and writes no end record. The report line says
    why; a find that fails is Not known. The start script still refuses a
    batch file, as a second check: without the first, the job lost a round
    on every run.
  - The read never runs a PowerShell command in the process of the run: a
    script that waits would hold the whole run (review of 2026-12-08,
    measured with a script that slept 40 seconds).
  - The read can take up to 35 seconds. After a read, the command checks
    the time of the run again before the claim.
  - `copilot-cli`: Copilot CLI 1.0.117 has `copilot login` and no command
    that reads the sign-in (`copilot --help` and `copilot login --help`,
    read 2026-12-08). A Not known for it would stop the Copilot CLI builder
    on every run. So the command does not check it, and that builder starts
    as before (SF-PC-COPILOT-SIGNIN-1).
  - Any other value of `needs`, or an entry with no `needs`, names no tool on
    the PC: the command checks nothing for it.
- At most 4 PC workers run at one time, from the shared group `pc` of the
  registry (`Get-SfWorkTypeRoom`). The command counts the workers it
  starts in the same run. While a builder with a claim runs on a type that
  is not in the registry, the free places are Not known, and the command
  starts no builder on the shared limit (SF-REGISTRY-REMOVE-1).
- The start: the command reads the script from the default branch through
  the GitHub REST interface. It makes a new clone of the default branch in
  a folder of its own for each worker, and runs the start script there
  with the script contract above. The worker folders are under
  LocalApplicationData/SoftwareFactory/pc-workers, or under the full path
  in the environment variable `SF_PC_WORKER_ROOT`. The command writes that
  path in one form: single separators, none at the end, and no step up.
- The worker folder has a short name of a fixed length
  (SF-PC-WORKER-PATH-1): `<root>/<job folder>/<kind>-<round>-<worker>`.
  The job folder is 12 characters of the SHA-256 hash of the repository
  and the job. The last 8 characters are of the hash of the work type, the
  kind, the round and the start commit. So the part after the root is at
  most 42 characters, for any owner, repository or work type name. The
  command computes the same folder for the start, the status and the stop
  script of one worker. It writes the full names into `worker-folder.json`
  in the folder, before the clone.
- Before the claim, the command checks the length of the path of the clone.
  Over 160 characters, it posts no claim, and the line of the worker says
  to set `SF_PC_WORKER_ROOT` to a shorter full path. On Windows 11, git
  refused a clone into a path of 221 characters (SF-PC-WORKER-SANDBOX-1,
  2026-12-05). The limit of git is not measured: 160 leaves room for the
  files of the target.
- A clone that fails gives its reason in the line of the worker. When git
  says that a path is too long ("'$GIT_DIR' too big", measured), the line
  says "git refused the clone: the folder path is too long". When git says
  that a file name or a path is too long, the line says that a path in the
  clone is too long. Both say to set a shorter `SF_PC_WORKER_ROOT`.
  Otherwise the line keeps the first line of the git error, in quotes, with
  no control characters and at most 200 characters. It is text from a tool:
  it is shown, never obeyed. The command reads the error text line by line,
  and waits at most 5 seconds after git ends, also after a clone that
  works. A process that git started can hold the pipe open. Then the
  command keeps the lines it read, and with no line the reason is Not known.
- The worker reads its start record by its comment id, with the command
  `Get-SfWorkerJobText`, as the cloud worker does (What a worker reads as
  its task, above). The brief imports the module by the full path of the
  manifest of the running module, not by its name: no install puts the
  module in a folder of `PSModulePath`, and an import by name failed on the
  PC (SF-PC-WORKER-SANDBOX-1, measured 2026-12-05). The path is quoted for
  Bash and for PowerShell. When it holds a character that cannot be quoted
  safely in both, for example a dollar sign, the start script answers
  `failed` and starts no worker. Any account that can comment can post a
  newer comment with the same first line. The command writes the id of the start record that
  it checked into `start-record.json` in the worker folder, and the start
  script puts the id in the worker's brief. A file, not a field of the
  script input: only the module on the PC writes and reads it, and a new
  version of the schema would stop the cloud scripts.
- The command reads the labels again after the clone, just before the
  start script. A job stopped meanwhile starts no worker.
- A PC reviewer posts its own record comment (section 5, Who writes each
  record), with the record line of its start record last. The scripts of
  the PC reviewers are not built (SF-REVIEWER-RULES-CHECKOUT-1).
- The script's answer: `started` or `already-running` writes nothing more.
  `refused` or `failed` writes the end record `failed` with the reason. A
  script that cannot answer is Not known, and the command writes nothing.
- The status script reads the worker. When the worker ended and the job
  has no end record, the command reads the comments again, and then
  writes the end record `failed`. On `factory:stopped` the command runs the
  stop script, and then writes the end record `failed`.
- A worker past the time limit of its work type (section 14.3;
  SF-WORKER-TIME-LIMIT-1): the command runs the stop script. When the
  script answers that the worker stopped or does not run, the command reads
  the comments again, and then writes the end record `failed`. With any
  other answer it writes nothing, the worker counts as running, and the next
  run tries again. A worker whose start time is Not known is never stopped
  for it. A worker whose folder the command cannot find is not stopped, also
  past its limit (the next point). The command starts no worker for a start
  record past its limit, or with a time that is Not known. It checks this
  again after its claim.
- A worker folder that the command cannot find is Not known (built,
  SF-PC-WORKER-FOLDER-MOVE-1). The command finds a folder by its name. A
  new module version can give another name, and then a worker that runs is
  in a folder that the command does not find. The command does not look for
  the older names. The refusal also covers a name that nobody listed, a
  changed `SF_PC_WORKER_ROOT`, a deleted folder and a second PC.
  - Before the claim, the command writes the file `claim-<token>` into the
    worker folder, with the token of the claim in its name. The file holds
    the names of `worker-folder.json`, so the clean-up can read a folder that
    holds nothing else. After the claim won, the command moves the other
    entries of the folder aside and writes `worker-folder.json`, with the id
    of the start record. The claim file never moves, so there is no point
    where a stop loses it.
  - For a claimed worker, the folder counts only with the claim file of the
    lowest claim, or with `worker-folder.json` for the same start record.
    A worker of an older module has only the second file.
  - Without that proof, the command runs no status script and no stop
    script, and writes no end record. It makes no folder. The line names
    the possible causes, and says
    that the worker can still run and push. For a stopped job, and for a worker
    past its time limit, the line also says that the command stopped nothing.
  - A link (a symbolic link or a junction). When the worker folder, the job
    folder, the worker root or a folder above it is a link, the command
    posts no claim. A move, a claim file or a clone would act where the
    link points. The line says to set `SF_PC_WORKER_ROOT` to the full path
    with no link, or to remove a link that is the worker folder itself.
    A path that the command cannot read is refused in the same way, and the
    line says to make sure that the account can read it. Both lines name the
    worker folder by its last two names, never by the full path.
    This is the rule of SF-PC-WORKER-FOLDERS-1 for a delete, also for a
    root that the owner made a link. The command checks before it writes
    the claim file, and again before the move aside and before each entry
    moves. The check and the call are two steps: a change between them is a
    limit.
    `worker-folder.json`, the start record file and the clone come only
    after the second check. The status and the stop script read through a
    link: they delete nothing, and the files still prove the worker. So a
    worker that runs under a linked root is still read and stopped.
  - The move aside takes first what proves the folder for an earlier claim.
    So a move that stops partway never says that an earlier worker did not
    start. Then it deletes `run-worker.ps1`, and then it moves `worker.json`
    and the rest. So a move that stops partway never says that a process of
    the new worker began.
  - The start writes `run-worker.ps1` before the process begins, and
    removes it when no process began. So a folder with no `worker.json`
    has three answers. With no `run-worker.ps1`, no worker started: the
    status and the stop script answer `not-running`. With
    `run-worker.ps1` and `exit.json`, the worker ended. With
    `run-worker.ps1` alone, or none of the files of the command, the
    answer is `not-known`.
  - What the command can know, and what it cannot:

    | Case | What the command says |
    |---|---|
    | The run stopped after its claim, in the clone, or before the start script wrote `run-worker.ps1` | Known: no worker started. A later run writes the end record `failed`. |
    | The start script stopped between `run-worker.ps1` and `worker.json` | Not known. When the process began, the wrapper writes `exit.json` at its end, and the next run reads it. When it did not begin, only the owner ends the wait. |
    | The run stopped while it moved the files of an earlier start aside | Known: that earlier worker ended, and no new one started. A later run writes the end record `failed` for the new one. The report line can give the exit code and the denied calls of the earlier worker. |
    | A `worker-folder.json` that the command cannot read, or an older module that stopped just after its claim | Not known |
    | The folder has another name, or another root | Not known |
    | The owner deleted the folder | Not known |
    | Another PC won the claim (SF-PC-WORKER-TWO-PCS-1) | Not known |
    | The clean-up deleted the clone of an ended worker, or its whole folder (SF-PC-WORKER-FOLDERS-1) | Not read: that worker has its end record, and its job ticket is closed. |
    | A new start moved the files of an ended worker aside | Not read when that worker has its end record. Without one, Not known: the folder is the new worker's. |

  - What ends the wait: the end record of the worker, or the owner. Up to
    the time limit of the work type (section 14.3), the coordinator reads a
    worker that runs, and the job waits. Past the limit, the coordinator
    reads the worker as failed from its start record. The job then waits for
    the owner with the reason (section 5, A worker past its time limit).
    Each run of the command looks for the folder again. If the folder is
    back past the limit, the command runs the stop script.
  - The line gives the owner the end record to post when the worker does not
    run, and names the accounts that count: one in `owners` for a builder,
    and a trusted source of the same kind for a reviewer or a security
    reviewer. The coordinator reads that comment as a failed worker. The job
    ticket and the app do not show the line (SF-PC-WORKER-NOT-KNOWN-WORD-1).
  - A builder that is Not known keeps its place in the limit of PC workers,
    also past its time limit.
- Time: the command checks the time before each step. It starts a worker
  only in the first 260 seconds of a run, and runs a script only in the
  first 450 seconds. So the command ends in the 10 minutes of the prompt.
- The worker runs inside a small pwsh script in its folder. That script
  sends the tool's output to `worker.log` and writes `exit.json` with the
  exit code. The status script knows the process by its id and its start
  time. The stop script ends the process and every process that it
  started.
- The worker gets no variable of the Claude Code session that runs the PC
  command (SF-PC-WORKER-CLEAN-ENV-1). Claude Code puts variables of its
  session into each process that it starts: `CLAUDECODE`,
  `CLAUDE_CODE_SESSION_ID`, `CLAUDE_PID`, `CLAUDE_EFFORT`, `CLAUDE_JOB_DIR`,
  and the session's messaging socket and token. With that token, a script proves that it belongs to the session
  (https://code.claude.com/docs/en/env-vars.md, read 2026-12-08). A builder
  is a separate worker, so it must not hold them.
  - The rule (`Test-SfPcSessionVariableName`): a name that starts with
    `CLAUDECODE`, `CLAUDE_CODE_` or `CLAUDE_AGENT_SDK_`, and the names
    `CLAUDE_PID`, `CLAUDE_EFFORT` and `CLAUDE_JOB_DIR`. Case is ignored, as
    Windows ignores it. The rest of the environment stays: `claude`, `gh`
    and `git` need PATH and the profile folders.
  - `CLAUDE_EFFORT` is the effort level of the session. `CLAUDE_JOB_DIR` is
    the job folder of a background session. Write and Edit there do not ask
    for permission, and Claude Code deletes the folder with the session (the
    same page). The env-vars page lists no other name outside the prefixes
    that Claude Code sets in its processes.
  - The rule keeps 21 names of the `CLAUDE_CODE_` family. 20 of them sign
    the tool in, choose the provider, or give the certificates of the
    connection, for example `CLAUDE_CODE_OAUTH_TOKEN`,
    `CLAUDE_CODE_USE_BEDROCK` and `CLAUDE_CODE_CLIENT_CERT`. The last is
    `CLAUDE_CODE_GIT_BASH_PATH`, the path of Git Bash on Windows when it is
    not on PATH. Without it, a builder on such a PC can lose its Bash tool
    (the same page). The owner sets these names for his own `claude`. None
    was set in the Claude Code Desktop session that the maintainer read on
    2026-12-08.
  - The rule keeps every `ANTHROPIC_*` name. The page lists
    `ANTHROPIC_API_KEY`, `ANTHROPIC_AUTH_TOKEN` and `ANTHROPIC_BASE_URL` as
    the API key, the token and the endpoint of the tool. A builder that
    loses one of them can fail to sign in. The Desktop session of
    2026-12-08 set only `ANTHROPIC_BASE_URL`, to the public endpoint of the
    Claude API. So the builder sends its requests to the same endpoint.
  - The start: the wrapper starts with UseShellExecute set to true, and
    .NET then refuses a change to the environment of the start (measured on
    2026-12-08). So the command removes the variables from its own process
    for the start only, and puts each one back with its value, also after a
    failure (`Invoke-SfPcWithoutSessionVariable`). The wrapper changes no
    variable, so the tool gets the same environment. A test with real
    processes reads the names in the tool's environment.
  - The sign-in read uses the same rule. It answers whether the builder can
    sign in, so it reads with the builder's environment. A session variable
    can change the sign-in: with `CLAUDE_CODE_SIMPLE` set to 1, Claude Code
    reads no OAuth token and no keychain credential (the same page). The read
    changes only the copy of the environment of its own start.
  - The other variables of the Desktop session, and a `CLAUDE_CODE_` setting
    of the owner outside the 21 names, are to decide
    (SF-PC-WORKER-CLEAN-ENV-2).
- The tools: `claude -p` with `--permission-mode acceptEdits`,
  `--allowedTools Bash,PowerShell`, `--permission-prompts none` and
  `--output-format json` (headless page, read 2026-12-05 and 2026-12-08).
  On Windows, Claude Code has a `PowerShell` tool beside `Bash`, and a bare
  `PowerShell` rule allows every PowerShell command
  (https://code.claude.com/docs/en/permissions.md, read 2026-12-10). The
  fourth sandbox run (2026-12-10) measured that `Bash` alone denied the
  builder's two PowerShell test runs. A probe the same day measured that
  `Bash,PowerShell` allows a script run through the PowerShell tool
  (SF-PC-BUILDER-GH-DENIED-1).
  `copilot -p` with `--allow-all-tools` and `--deny-tool shell(curl)`. A builder must push, so
  this call allows `git push` and `gh`, which SF-COPILOT-CLI-1 denied. The
  fifth sandbox run (2026-12-10) measured the `claude -p` call: the builder
  pushed its branch, with no denial. A live run of the `copilot -p` call is
  to prove (SF-PC-WORKER-SANDBOX-1).
- A denied tool call names itself (SF-PC-BUILDER-GH-DENIED-1). In the third
  sandbox run, Claude Code denied the builder's `gh api` command, and only
  the builder's own words recorded it.
  - The JSON result of Claude Code lists each denial in
    `permission_denials`, with `tool_name` and `tool_input` (headless page
    and the Agent SDK TypeScript page, read 2026-12-08). Probe A
    (2026-12-08) measured only that the `json` output has the field: its
    list was empty. The shape of one denial comes from the Agent SDK page
    alone. That page gives `tool_input` no fields, so the key `command` of
    a Bash denial is not verified. The fourth sandbox run (2026-12-10,
    SF-PC-BUILDER-GH-DENIED-1) measured a denial of the `PowerShell` tool:
    its `tool_input` has the key `command`, and the key `description`.
  - When a Claude Code builder ended, its status script reads `worker.log`.
    The reason of the status script names the count, then at most 3
    denials, each with the tool and the command.
  - A denied command is text from a tool. Line breaks become spaces, and
    control and format characters go. A tool name is cut at 60 characters,
    and a command at 200. The report line shows it, and nothing obeys it.
  - The reason goes into the report line of the worker, never into the end
    record. So a denied command never goes to GitHub.
  - A `worker.log` that is missing, too large (over 8 MB), a link or no plain
    file, not the JSON result, or not in the documented shape is Not known for
    the denials. It never reads as "no denials". The command does not open a
    named pipe: that open waits with no end.
  - One log cannot hold the command (SF-PC-OWN-END-DENIALS-1). The reader looks
    only at a line that holds `"result"`, from the last line back, and at most
    at 100 of them. Claude Code prints its result when the run ends, on one
    line. So only 100 later lines with that word can hide it, and then the
    answer is Not known. One parse has no time limit of its own. The 8 MB and
    the 1024 levels of `ConvertFrom-Json` limit it. The slowest text of 8 MB
    that was tried took 4 seconds for a parse and 9 seconds for the read
    (Linux, 2026-12-24). A crafted log of 8.3 MB used 1.9 to 3.4 GB of memory
    in the review. The size of a true result has no known limit, because a
    denial holds the whole input of the tool. So a smaller limit for one line
    could hide a true denial (SF-PC-DENIAL-READ-MEMORY-1).
  - A builder that posts its own end record is named too (built,
    SF-PC-OWN-END-DENIALS-1). The command reads the status only of a worker
    with no end record, on a job ticket at Building, at Review or stopped. So
    a builder that posted its own end record got no status script, and no
    report named its denials. Before the starts, the command now walks the
    worker folders on the PC. It reads the log of each ended Claude Code
    worker of the target, and adds one line. This costs no read of GitHub, so
    the job ticket can be in any state, or closed.
  - One time for each worker. An empty file beside the worker folder is the
    mark: `<worker folder>.<start record id>.denials-shown`, or
    `.denials-not-known`. A log that is Not known is said once. A later run
    that can read it still names the denials. When a status script already
    named them, the same mark counts, and a later line leaves them out.
  - The mark is a local file, not a record on GitHub. It is no state of a job:
    it says what this PC showed of a log that only this PC has. A lost mark
    shows a line again, and changes no job. A mark on GitHub would also tell
    everybody who reads the job ticket that a command was denied.
  - The command writes the marks as its last act, just before it gives the
    report. A run that stops earlier leaves no mark, and the next run shows
    the line. Only one of two runs at once can make the file, and the other
    leaves the line out. A mark that cannot be written shows the line again.
    One gap is left: a run that stops after the mark and before its output
    loses the line. The command cannot know that the session showed its
    output.
  - A worker can change its folder. So nothing read there decides more than a
    report line. The names in `worker-folder.json` must give the name of the
    folder. The command follows no link. Below the worker root, a link is Not
    known, one time. When the worker root or a folder above it is a link, the
    command reads no log, and the report says so in each run. Just before it
    writes a mark, the command checks the path again. The check and the read
    are two steps, so a process that changes the folder between them is a
    limit.
  - A start into the folder of an earlier worker moves its files into a new
    folder beside it (`<name>-old-<8 characters>`), so its log stays. There is
    no copy: the log is in one folder at each point. The first folder keeps its
    name and the file `claim-<token>` at every point where a run can stop.
    The order is part of the proof. `worker-folder.json` moves first,
    `worker.log` moves after the other files, and `start-record.json` moves
    last. So a run that stops in between leaves the log in the first folder,
    with the id of its start record. The names are in the new folder, with the
    same id. The next run reads both and names the denials.
  - A start that stops before the move is complete leaves files of the earlier
    worker in the folder. The status script of the new worker reads them. The
    denials in that log are not of the new worker, so its line leaves them
    out, and the line of the earlier worker names them.
    When no file gives the names of the earlier worker, it has no such line. Its
    denials then stay in the line of the new worker, until a report showed them.
  - A folder with no `worker-folder.json` that the command can read gets the
    line Not known, one time. A claim file proves nothing here: the folder of
    each started worker has one. When the file is not there at all, two things
    still say whose log it is. One is a mark for the start record id in its
    `start-record.json`: then the folder gets no line. The other is an `-old-`
    folder beside it with the names of that id: then the denials get their
    line. When `start-record.json` is gone too, and the line of a status script
    names the denials, that line counts for the folder. No line Not known
    follows it, unless the time of the status logs is over: then no mark is
    written, and that line can still come.
  - The mark of such a folder is `<worker folder>.0.denials-not-known`. It is
    for what is in the folder, not for one start record. So the mark goes
    where the files go, and a later worker in the same folder gets its own
    line:
    - A mark that is there before the start moves with the files. The new
      folder gets the mark first, and the old mark goes when all files have
      moved. A start that stops between the two leaves both marks, until the
      next start into that folder.
    - A mark that this run still holds back is written after the starts and
      the clean-up. By then this run or another one can have moved the files.
      The command keeps the size and the write time of the log that it read.
      At the end, it holds the lock of the worker folders, finds the folder
      that has that log now, and writes the mark for that folder. With no log,
      it uses `exit.json` or `worker.json`.
    - When no folder has that log, or the lock is not free, the command writes
      no mark. A later run then says the line again. The same holds for a run
      that stops before its marks.
    - The mark of a start record needs none of this. The id is in its name, and
      no step moves it.
  - A file that does not move stops the start, and the report says so. The log
    then stays in one of the two folders, and it is still named one time.
  - An earlier worker that still runs at that start keeps its folder: the
    command posts no claim. An `-old-` folder with no `worker.log` gives no
    line.
  - Two runs at once are a limit. One run can read a folder while the other
    moves the log out of it. Its line can then say Not known. A later run still
    names the denials.
  - The clean-up of the folders runs after this step, and before the marks of
    the run. So a mark that it finds is one of an earlier run. It deletes a log
    only with that mark. How a worker folder goes away, below, has the rule.
  - The step has three parts: the logs of the lines of the status scripts, the
    list of the folders, and the logs of those folders. Each part has its own
    10 seconds, and begins no read after them, or after the first 510 seconds
    of a run. So planted folders cannot take the time of the logs.
  - One read that began goes on to its end. The read of the names of one folder
    is such a read: 400,000 names took 13.7 seconds (Linux, the review of
    2026-12-24). A stop inside it would hide the last names in every run,
    because the file system gives them in its own order.
  - A status line whose log the command had no time to read keeps its words,
    and gets no mark. The report then gives that worker no second line.
  - One report shows the lines of 20 worker folders at most. The report says
    how many of the listed folders wait, and only a line that shows gets a
    mark. Each run takes the folders in a new random order, those with no mark
    first. When the list is complete, the marks can be written and the time is
    enough for 20 logs, N waiting folders take N/20 runs, rounded up. When
    not, no fixed number of runs is sure. Then the chance of a folder in each
    run is the part of the folders that the run lists, times the part of the
    waiting folders that it shows. No folder keeps a place before the others.
  - Between the start of the process and the write of `worker.json`, another
    run cannot tell that the worker runs. So a folder that says that a process
    began (`run-worker.ps1`, and no `worker.json` and no `exit.json`) gets no
    line until `run-worker.ps1` is as old as the grace time of a claim (15
    minutes). After that, its denials are Not known, one time. The status
    script answers Not known for such a folder at any age.
  - The JSON output changes only what Claude Code prints. The builder still
    posts its end record with `gh`.
  - Copilot CLI 1.0.117 has `--output-format json`, but its help names no
    field or event for a denied tool call (`copilot --help`, `copilot help
    permissions`, read 2026-12-08). So the call of Copilot CLI does not
    change, and the factory reads no denial from its `worker.log`. When a
    Copilot CLI builder ended, the reason of its status script says that the
    permission denials are Not known, and why. Silence would read as "no
    denials" (SF-PC-COPILOT-DENIALS-1, which stays open for the probe).
- Measured on Windows 11 in `factory-sandbox` on 2026-12-05
  (SF-PC-WORKER-SANDBOX-1, job ticket 41). The command claimed a start
  record, cloned, and started the Claude Code builder. A second run read it
  as starting, and started no second worker. The `claude` command was not
  signed in, so the worker ended in seconds with exit code 1. Nothing checked
  the sign-in before the start. The sign-in read before the claim fixes it
  (SF-PC-TOOL-SIGNIN-1); a sandbox run is to measure
  (SF-PC-TOOL-SIGNIN-SANDBOX-1). A worker folder with
  a long path stopped the clone, and the report gave no reason. The short
  worker folder, the path check and the reason fix it (SF-PC-WORKER-PATH-1);
  a run with the default root is to measure. No builder has pushed a branch from the PC yet.
- The fixed prompt imports the module by its name. That works only with
  the module in a folder of `PSModulePath`. The module is not on the
  PowerShell Gallery (SF-GALLERY-PUBLISH-1). A plain copy of the module
  folder cannot read the registry, because it holds no schemas (measured
  2026-12-05). The folder that `tools/Build-SfModulePackage.ps1` makes holds
  them, and it works by its name (section 14.6; SF-MODULE-PACKAGE-1).
- One PC for each target. The status script reads the processes of this PC
  only. A worker whose claim another PC won is Not known here
  (SF-PC-WORKER-TWO-PCS-1).
- A test reads the files of the PC part for calls that only one operating
  system has.

**How a worker folder goes away** (built, SF-PC-WORKER-FOLDERS-1). Each
worker leaves a full clone of the target on the PC. The last step of each
run of the PC command deletes what the ended workers left. A wrong delete is
the worst result, so doubt keeps the folder.

- Three conditions, each read fresh: the job ticket is closed, it has the
  end record of the worker, and no process of the worker runs. When one is
  Not known, the folder stays, and the report says so.
  - The start record id in `worker-folder.json`, or in the newest claim file,
    names the worker. The end record is read as the start reads it
    (`Get-SfJobWorkers`).
  - `worker.json` names the process, with its id and its start time. The
    worker does not run when no process has that id. While a process has that
    id with another start time, the folder stays, unless `exit.json` holds an
    exit code: the wrapper writes that file as its last step. Why: on Linux,
    .NET gave a different start time for one process to each process that
    asked (measured on 2026-12-24). So a worker that runs can look like
    another process. Windows and macOS are not measured. The status and stop
    scripts compare only the start time (SF-PC-WORKER-START-TIME-1).
  - A folder with no `worker.json` has no worker that runs in two cases. It
    has no `run-worker.ps1`, which the start script writes before it begins
    the process. Or `exit.json` holds an exit code. In each other case the
    process is Not known, and the folder stays
    (SF-PC-WORKER-FOLDER-NO-PROCESS-1).
  - The process is the wrapper of the worker. A process that the tool started
    and left is not known to the command (SF-PC-WORKER-CHILD-PROCESS-1).
- What goes, and when. The clone goes in the first run that finds the three
  conditions. The other files of the folder, with `worker.log`, stay for 14
  days. This is the same for a worker that failed and one that finished.
  - Why 14 days: an owner who looks once a week can miss one week and still
    read the log. The files without the clone are small.
  - The 14 days begin at the later of two times that GitHub gives: the close
    of the job ticket, and the end record. The clock of the PC says when they
    end. A time that cannot be read, or that is after that clock, keeps the
    log and is Not known. A PC clock that is wrong and too early keeps the log
    longer. One that is too late deletes it sooner.
- No log goes before a report showed it. The log of a Claude Code worker holds
  the commands that Claude Code denied. The clean-up deletes the folder only
  when a mark of the denial report is there (`Test-SfPcDenialsWait`). A mark
  that says Not known counts too: a report said it.
  - The command writes its marks after the clean-up. So the report of one run
    names the denials, and a later run deletes the folder. The 14 days are
    the shortest time, and not the longest.
  - The clone goes at any time. With no log, or with a tool that names no
    denials, no mark is needed.
  - A folder that holds only the names of a log in the first folder also
    stays, until that log has its mark.
  - A log that never gets a mark stays, and never in silence. Each run that
    takes the folder says that the log stays and why, and that the command
    perhaps cannot write its marks. When the marks can be written, each folder gets its
    line in some run (A denied tool call names itself, above).
  - The marks go after the first folder and each of its `-old-` folders, and
    then the job folder goes. A mark whose folders are gone goes in the next
    run, for at most 100 folders in a run. A mark that cannot be deleted
    gives a line.
- One place gives and reads the names of the worker folders, with and without
  `-old-<8 characters>` (`Get-SfPcAsidePath`, `Get-SfPcFirstFolder`,
  `Test-SfPcWorkerFolderName`). The denial report, the clean-up and the start
  all use it. They compare paths as text, so `Get-SfPcWorkerRoot` gives the
  worker root in one form.
- The time. The denial report has three parts of 10 seconds before the starts.
  It begins no read after the first 510 seconds. The clean-up runs after the
  starts, with the same 510 seconds for a new folder and 570 for a delete. The
  marks and the report come last. So a slow denial report takes at most its own
  time, and one read, from the starts and the clean-up.
- Only a folder that the factory made. The names in `worker-folder.json` or in
  a claim file must give the name that the folder has
  (`Get-SfPcWorkerFolder`). When the files name more than one start record,
  the folder is that of the newest one. So a folder with only a claim file is
  known, and a folder that a new start has claimed stays until that worker
  ends. A folder of
  another repository stays with no line: the task of that target reads it.
  Each other folder in the worker root is Not known, and stays. One line
  gives their count (SF-PC-WORKER-FOLDER-NO-NAMES-1).
- No link that is there is followed. When the worker root, a folder above it,
  the job folder or the worker folder is a link, nothing goes. A link inside the
  clone goes, and its target stays. Each delete call deletes one entry and
  never recurses, so a link that is read wrong ends in a refusal or in the
  delete of the link. The code reads every folder above the entry again just
  before each call that lists or changes something: a delete, a move aside, a
  change of the read-only mark, a new worker folder and the lock file. The
  last four also read the entry itself, because the call would act on the
  target of a link. At the first link, the command stops with Not known.
  - The limit: that read and the call are two steps. A process that puts a
    link in the path between them sends that one call through the link. That
    call can be a delete, a move aside, a change of the read-only mark or a
    new file. The next read stops the command.
  - The move aside, below, makes that harder and does not close it. Measured
    on Linux on 2026-12-24: a process that wrote to the old full path no
    longer reached the folder. One with its working folder inside still did.
    A process that lists the job folder can also read the new name.
  - The read-only mark goes only from a file with one name. The mark belongs
    to the file, so it would also go from a hard link outside the root. A
    read-only file with more names stays when the system refuses its delete.
- First aside, then the delete. The command gives the clone, or the folder, a
  new name in the same place (`<name>-old-<8 characters>`), and then deletes
  that. So a start into the same folder never meets a delete that runs. The
  check, the move and the making of a folder hold one lock file in the worker
  root (`.folders.lock`), so two runs never do them at one time.
- A start into the folder of an earlier start uses the same rule. The
  entries of the old folder move into a new folder beside it, all but the
  claim file of the new start, and `run-worker.ps1` is deleted. The clean-up
  deletes that folder when the three conditions hold. The command checks
  before the claim and again after it. When the old process runs or is Not
  known, or a link is in the path, the command posts no claim. After its
  claim, it then moves nothing and starts nothing.
  - A start is refused too while any process has the id of the old worker and
    the folder has no exit code: that process can be another program. The
    status script answers `not-running` for that folder. It deletes nothing,
    so it needs less proof.
  - When the files do not say which process the worker had, the start, the
    clean-up and the status script all say Not known. The start and the
    clean-up say it too when the PC does not answer the read of the process.
  - In each of these cases the report line names the folder by its last two
    names. The owner can delete it by hand when the worker does not run.
- A file that cannot be deleted is Not known, and never ends the run. The
  rest goes, and the next run tries again. The files that a check reads go
  last, one by one, and only when the rest is gone: `start-record.json`,
  `worker.json`, `exit.json`, the claim files and then `worker-folder.json`. So a delete that
  stops after any file leaves a folder that the next run can delete.
- An empty folder with a name that a move aside gives goes too. A start that
  stopped just after it made the folder leaves one, and so does a delete that
  stopped before its last step. It holds nothing, so no job ticket is read.
  Under the lock file the command reads it again and deletes it with the call
  that does not recurse. A start makes such a folder and moves the files under
  the same lock, so no start can be about to use it. One run deletes at most
  10. The report gives the count. Another empty folder stays
  (SF-PC-WORKER-FOLDER-NO-NAMES-1).
- The reads. The list of open issues, which the run has already, takes out
  each open job with no read. A folder with no clone that is younger than 14
  days costs no read. Each other folder costs one read of the issue, and one
  of its comments when it is closed. One run reads at most 10 folders, in a
  new random order each time. So folders that stay never block the others for
  good, whatever the time between the runs. The clean-up runs after the
  starts. It begins a folder only in the first 510 seconds of a run, and it stops a
  delete after 570 seconds. It also runs while the factory is paused: it
  starts nothing and writes nothing on GitHub.
- Measured on Linux only, with symbolic links. What Windows does with a
  junction, a hard link, a read-only Git object, a locked file and the start
  time of a process that runs is not measured
  (SF-PC-WORKER-FOLDERS-WINDOWS-1).
- **No real PC run has proven the clean-up.** CI runs the unit tests on
  Windows, and that is no run of the PC command with a real worker. The
  clean-up has no switch: it is on in the first PC run with this version. So
  SF-PC-WORKER-FOLDERS-WINDOWS-1 comes before the first real PC run, and its
  steps use a temporary worker root and `factory-sandbox` only.

**Anthropic's cloud.** From the cloud scheduled tasks page
(https://code.claude.com/docs/en/routines.md, read 2026-12-04):

- A GitHub trigger starts a new session for an issue that is "opened,
  edited, closed, reopened, labeled, assigned, or otherwise updated".
  "Within each category you can pick a specific action", or all actions of
  the category. The page lists filter fields for pull requests only, and it
  does not list the names of the issue actions. So a task can start on one
  issue action, and no filter on a label name is documented. Measured in
  factory-sandbox on 2026-12-04 (SF-WORKER-START-CLOUD-1): a trigger on the
  event `issues.labeled` with the filter `issue.labels` in `start:builder`
  was saved with its filter, and one label event started one run. Measured
  in `factory-sandbox-public` on 2026-12-30 (SF-CLOUD-WORKER-NOISE-1): this
  filter reads the labels that the issue has, not the label of the event. So
  while `start:builder` is on the issue, each label that anybody adds starts
  one more session. The removal of a label starts none.
- "Claude Code doesn't reuse sessions across events": each event starts
  its own session.
- "GitHub webhook events are subject to per-task and per-account hourly
  caps. Events beyond the limit are dropped until the window resets." Each
  run uses the owner's plan, and the spend limit of the settings file
  counts it (SF-SPEND-LIMIT-1).
- Each run clones the repository, and "Claude starts from the repository's
  default branch unless your prompt specifies otherwise". "Claude pushes
  its work to a branch prefixed with `claude/` unless your prompt directs
  it to push to another branch." So the prompt names the job branch.
- The other trigger is the API trigger: a POST to the task's own `/fire`
  address, with a bearer token that belongs to that one task and is shown
  once. It starts only the task it names, at most 30 times an hour. The
  coordinator's host would hold that token, which is a secret.
- The model and the effort of a task are set in the task, on the web. The
  page gives no model field for a fire or an event.
- The page names no call that stops a session or reads its state. The
  owner can archive a session on claude.ai, and the run then reads as
  cancelled.
- A cloud scheduled task belongs to one claude.ai account (section 14.5).

Decided 2026-11-30 by the owner (SF-CLOUD-WORKER-START-DECISION-1): the
GitHub trigger on issue events starts a cloud worker. It uses more runs and
needs no secret. A cloud builder built one item this way, with a fixed
prompt (SF-CLOUD-BUILDER-1).

Built in SF-WORKER-START-CLOUD-1. The run in the sandbox is done (below):

- **The fixed prompt** of a cloud builder is
  `src/routines/cloud-worker.prompt.md`. The two Claude cloud reviewers have
  prompts of their own (section 5, How a Claude cloud reviewer works). It holds
  no job detail. Only the target repository and the work type go into it
  when the task is made. The "Default" cloud environment has no `pwsh`
  (measured, section 5), so the prompt gets PowerShell with the same pinned
  lines as the coordinator's prompt (SF-ROUTINE-PWSH-1).
- **One command decides the start**, never the model:
  `Invoke-SfCloudWorkerStart`, with the repository, the issue number of
  the event and the work type. It reads the settings file and the registry
  from the default branch, and the job ticket and its comments fresh. A
  start record counts only from a coordinator source of the settings file.
  The command starts nothing for a start record that has its end record,
  for a start record of another work type, for a kind that the work type
  does not fill, for a stopped job, and for an issue that is not an open
  job ticket. A read that fails is Not known, and the command starts
  nothing. The command reads the pause as the coordinator does (section
  14.2). While the factory is paused, or the pause is Not known, it starts
  nothing. The same is true while the job has a read wait, or
  while nobody can say if it has one (section 14.1).
- **Two events at once start one worker.** Each run posts one claim
  comment on the job ticket. Its first line is `claim worker <kind> round
  <n> commit <commit or none> type <work type> token <token>`. In
  Anthropic's cloud, a second line can be `Session: <address>`, the page of
  the session on claude.ai (The session line, below). The line after it is
  `Model: <id>` (The model line, below). The run
  waits 10 seconds (the claim wait of the coordinator) and reads the job
  ticket again. Only the run whose claim has the lowest comment id starts
  the worker. A claim counts only when it comes after the start record,
  and only from an author whose end record for that kind would count. A
  run that finds a claim on its first read posts none. One work type can
  fill two roles, and the coordinator then starts two workers in one step.
  So a run takes the oldest start record that has no claim, and a run whose
  claim lost looks for another start record. One run posts at most 3
  claims. A claim is never taken over: when its run stops before the worker ends, the time limit of
  the work type ends the wait (section 14.3).
- **The session line** (SF-APP-ONE-JOB-1). A cloud session has its own id in
  the environment variable `CLAUDE_CODE_REMOTE_SESSION_ID`, with the prefix
  `cse_`. Its page is `https://claude.ai/code/` and the same id with the
  prefix `session_` (the page "Cloud environments" of Claude Code, section
  "Link output back to the session", read 2026-12-31). The command writes the
  line only when the id is `cse_` and 8 to 128 letters and digits. With no id
  or another form, it writes no line, and the start goes on. The line decides
  nothing: no reader of a claim uses it to start a worker. The control panel
  shows it as a link.
  - The job ticket of a public target shows this address to everybody. The
    address alone opens nothing: a session is private until its owner shares
    it, and a shared session still needs a sign-in to claude.ai (the page
    "Share a cloud or Remote Control session" of Claude Code, read
    2026-12-31). If the owner shares a session, a person with the address can
    read all of it. That the sandbox session of another account stays closed
    is not measured.
- **The model line** (SF-MODEL-NEWEST-1). In Anthropic's cloud, the command
  writes `Model: <id>` after the session line, or on the second line when there
  is no session line. The id comes from the log of the session (The newest
  Claude model, above). When the model is not known, the line is
  `Model: Not known`. The line decides nothing: no reader of a claim uses it to
  start a worker. No other place writes this line. The command on the PC and
  the factory workflow of the Copilot cloud agent do not name a model.
- **The start script** comes from the default branch: the command reads
  its text with the GitHub REST interface, and runs it in a new process
  with a time limit of 120 seconds. With `started`, the session is the
  worker: the command prints the kind, the job ticket, the start record,
  the branch, the agent file and the two end record lines, and the prompt
  tells the session to do that work. The session reads the start record with
  a second command, `Get-SfWorkerJobText` (What a worker reads as its task,
  above). With `refused` or `failed`, the
  command writes the end record with `failed`. With `already-running` it
  writes nothing. With an answer that is Not known it writes nothing, and
  the time limit of the work type ends the wait.
- **The run that reads the job ticket before the start record.** Each step
  that starts a worker writes its labels first and the start record after
  them (section 5). Measured in `factory-sandbox` on 2026-12-04, with
  read-only calls: the start record came 4 seconds after the first label
  event of one start (the coordinator as a cloud scheduled task), and 2
  seconds after it in another (the coordinator in GitHub Actions). A label
  event started a run in about 12 seconds (measured, section 5). So the
  run of an early event can find no start record, and it starts nothing.
  The answer: for a work type in Anthropic's cloud, the coordinator writes
  the label `start:<kind>` AFTER the start record. The order is: remove a
  label of that name that an earlier start left, post the start record,
  add the label. GitHub then makes a new label event, and the run of that
  event finds the start record. A coordinator run that stops after the
  remove leaves no start record and no label, and the next run does the
  step again. A coordinator run that stops after the start record leaves a
  running worker with no start label: the next coordinator run writes the
  label. The remove comes before the start record, because an old label
  beside a new start record would get no label event. The label only makes an
  event. It is never proof: the command reads the start record. Work types
  of other places get no start label.
- **When the start label comes off** (SF-CLOUD-WORKER-NOISE-1). In two
  rounds of one job in `factory-sandbox-public` on 2026-12-30, labels that
  stayed on the job ticket started 4 more builder sessions and 3 more
  reviewer sessions. Each one ended after about 25 seconds and did no work,
  but it used the owner's plan. The rules:
  - A start label is needed only while a worker runs that no run claimed
    (`Get-SfNeededStartLabel`). It is not needed after the claim comment,
    after the end of the worker, or past the time limit of the work type.
    The claim is enough: the session that posted it reads the start record,
    never the label. Only a claim counts that comes from an account that may
    end that kind of worker. The comment of a stranger takes no label off.
  - The first coordinator run that reads the job so removes the label, before
    it adds any other label. It does this also while the job only waits. So a
    label that another account adds during the run of a worker starts no
    session either. The cost: with the comment lock, that run posts one claim
    and one release on the lock issue for each worker.
  - The new start label is the last label that a step writes. The label
    `ready-to-merge` (section 4) is added only when no start label is on the
    job ticket, so it starts no session.
  - The repair of a missing start label reads the same answer. So it writes
    the label again only for a worker with no claim, and it never undoes a
    removal. If a read does not list a claim or a start record yet, a label
    can come off or come back one time too many. The next run corrects it.
    A session that the label starts then finds the claim and does nothing.
  - A removal makes an `unlabeled` event. The coordinator as a cloud scheduled
    task takes each issue event of the target, so a removal can start one more
    coordinator run there. Not measured. As a GitHub Actions workflow it gets
    no run from its own label writes.
  - If somebody deletes a claim comment while its worker runs, the repair
    writes the start label again. That can start a second worker.
  - When the state of one worker with no claim is Not known, or the registry
    does not name the work type of a running worker, no label comes off. A run with a
    failed read removes none: its one write is the count (section 14.1).
  - A removal that GitHub refuses stops no job. The label costs a session and
    moves nothing, so the next label write or the next run tries again.
  - A run that stops after the removal leaves the job in the same state with
    one label less. The next run does the step again.
  - A job at Merged or at Stopped needs no start label, whatever its records
    say. The coordinator and the merge command remove each start label before
    they add `factory:merged`. No part of the factory writes
    `factory:stopped`. When an owner adds it, the next coordinator run for
    the open job ticket removes the start labels.
  - **The event of a closed job ticket** (SF-CLOSED-START-LABEL-1,
    SF-READY-TO-MERGE-1; decided by the owner). A person closes a job ticket,
    or GitHub closes it after a merge outside the merge command. The
    coordinator steps that job no more. The run of an event of the closed job
    ticket removes its start labels and `ready-to-merge`, and changes nothing
    else. The other labels stay as history. The rules:
    - Only a job ticket: an issue with a `factory:` label that is not the
      control issue or the lock issue. Any other closed issue stays as it is.
    - The run takes the lock as for every other label write, and reads the
      job ticket again after the claim. With none of these labels, it posts no
      claim. If the job ticket is open again, the run steps it.
    - A run that finds the job ticket closed between two steps does the same
      and stops. It never makes a closed job ticket wait for the owner.
    - A pause changes nothing here: the removal starts no worker and merges
      nothing.
    - A removal starts no cloud session: the cloud tasks start on `labeled`
      only. The run of its `unlabeled` event finds no such label and writes
      nothing, so there is no loop.
    - If GitHub sends no event, if the run stops early, or if GitHub refuses
      the removal, the label stays until the next event of that job ticket.
      The hourly run reads open issues only. The label then merges nothing. A
      label that somebody adds beside a start label starts one session, which
      finds no open job ticket and does nothing.
  - The claim comments stay. They say which run started each worker, and the
    commands read them: without its claim, a worker could start twice.
  - What remains: a step that starts the reviewer and the security reviewer
    writes two start labels. The second one starts one more reviewer session,
    so one for each such step. A label that is added between a start label and
    its claim also starts one more session. The count in the sandbox after
    this change is to measure (SF-CLOUD-WORKER-NOISE-2).
- **Status and stop.** The status scripts of the Claude cloud builder and
  of the two Claude cloud reviewers answer `not-known`: the end record, or
  the record of the reviewer, on the job ticket says when the worker ended. The stop script answers `failed`, and its reason tells the
  owner to archive the session on claude.ai. A cloud worker does not read
  the stop label before it pushes (SF-CLOUD-WORKER-STOP-1).
- **The sandbox run** in `factory-sandbox` (2026-12-04; recorded in pull
  request 82 of this repository). One
  coordinator run routed job ticket 46 to the cloud builder. It wrote the
  start record, then the label `start:builder`. That one label event
  started one cloud worker run. The run got `Start: yes`, built the item
  on branch `factory/job-46`, pushed, and wrote its end record. From Ready
  to a pushed branch, the job took one coordinator run and one cloud
  worker run. The coordinator run was started by hand: the coordinator task
  fired on no issue event (SF-SANDBOX-COORDINATOR-EVENTS-1).
- **A label from GitHub Actions starts the task.** Measured in
  `factory-sandbox-public` on 2026-12-28 (SF-CLOUD-START-ACTIONS-LABEL-1): a
  workflow added the label `start:builder` with `GITHUB_TOKEN`, and the event
  had the actor `github-actions[bot]`. One session of the task started about 3
  seconds later. GitHub's rule that an event of `GITHUB_TOKEN` starts no new
  workflow run did not stop it. So the coordinator in GitHub Actions needs no
  other way to start a Claude cloud worker.
- **Not verified yet:** one job from Ready to Merged through the task
  (SF-FLOWS-1); how many runs one job starts to Merged, against the hourly
  caps and the spend limit; two label events at once in a real run; and
  the identity that posts a session's comments in a target whose owner is
  not the account of the task.

**A GitHub-hosted runner.** The entries of this place are GitHub's own
products: the Copilot cloud agent, and Copilot code review.

- The call that starts the Copilot cloud agent is POST
  `repos/<owner>/<repo>/issues/<n>/assignees` with the assignee
  `copilot-swe-agent[bot]` (measured from the PC with the owner's sign-in,
  SF-COPILOT-AGENT-1). GitHub's page says to use "a user token, for example
  a personal access token or a GitHub App user-to-server token"
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
  read 2026-11-30). The `GITHUB_TOKEN` of a workflow is not a user token.
  Until 2026-12-15 the command on the PC made the call, with `gh` as the
  owner (SF-COPILOT-AGENT-START-DECISION-1). Since 2026-12-15 a factory
  workflow makes it (How the Copilot cloud agent starts, below).
- **Measured on 2026-12-15** in `factory-sandbox-public`
  (SF-COPILOT-AGENT-START-PROBE-1):
  - Probe 1, a workflow with its own `GITHUB_TOKEN`: GitHub refused the
    call with HTTP 403 "Forbidden". It refused it with the permissions
    `issues: write` alone, and again with `issues: write` and
    `pull-requests: write`, which GitHub's answer header names. No
    assignee was added. So a workflow with `GITHUB_TOKEN` cannot start the
    Copilot cloud agent.
  - Probe 2, a Claude cloud scheduled task session (the owner's connected
    GitHub access through Anthropic's proxy): GitHub accepted the call
    with HTTP 201. The timeline shows the assignment by the owner's
    account. GitHub also added the owner's account as an assignee. The
    Copilot cloud agent opened a draft pull request 10 seconds later,
    recorded `copilot_work_started` 54 seconds after the call, and
    `copilot_work_finished` 47 seconds after that.
  - So a part in Anthropic's cloud can start the Copilot cloud agent with
    no PC. The owner did not choose that way (below): it puts a Claude part
    into the GitHub Copilot path.
- The same page gives the call an `agent_assignment` object with `model`,
  `base_branch` and `custom_instructions`. That is the place for
  SF-MODEL-CHOICE-1.
- The agent works on a branch `copilot/...`, not on `factory/job-<n>`, and
  it writes no end record. It cannot run `Get-SfWorkerJobText`, and what it
  reads of a stranger's comment is SF-COPILOT-AGENT-UNTRUSTED-TEXT-1. GitHub records `copilot_work_started` and
  `copilot_work_finished` on the pull request's timeline (measured,
  SF-COPILOT-AGENT-1). How its branch becomes the job's branch, and what
  writes its end record, is to prove (SF-WORKER-START-GITHUB-1).
- How a review by Copilot code review is asked for is to prove in the
  review bake-off (section 5, A reviewer that reads only a pull request).
- A worker that the factory itself runs on a runner (Copilot CLI or Claude
  Code in a workflow, section 14.5) needs a workflow that runs its start
  script. Since 2026-12-14 the second choice of Claude builder is such a
  worker: the Claude Code GitHub Action builder (Where builders run by
  default, above).
  No entry of the catalogue is such a worker yet. Its workflow is designed
  and built in SF-ACTION-BUILDER-1.

**How the Copilot cloud agent starts (the owner's decision of 2026-12-15;
SF-COPILOT-AGENT-START-NO-PC-1).** One way for every owner, inside GitHub:

- The coordinator posts the start record, and then adds the label
  `start:copilot-cloud-agent` to the job ticket. It uses the same order and
  the same repair as the label `start:<kind>` of a worker in Anthropic's
  cloud (`Get-SfWorkerStartLabel`, `Get-SfStartLabelRepair`). The label
  comes off by the same rules (When the start label comes off, above). The
  workflow reads the label of the event, so another label gives only a run
  whose job is skipped. No agent starts from it.
- The factory workflow `.github/workflows/factory-copilot-start.yml` of the
  target runs on `issues: labeled`. Its job runs only for that label. The
  template is `src/SoftwareFactory/Templates/bootstrap/factory-copilot-start.yml`.
- The workflow runs the command `Invoke-SfCopilotAgentStart` of the factory
  module from `.factory/module/`, as the GitHub Actions coordinator does
  (section 14.5). The command uses the rules of the Claude cloud start: the
  start record from a coordinator source, no start with an end record, the
  pause, one claim, and the end record with `failed` after `refused` or
  `failed`. The command reads the start script of the work type from the
  default branch, and the start script makes the call.
- The call is POST `repos/<owner>/<repo>/issues/<n>/assignees` with
  `copilot-swe-agent[bot]`, the measured call. The script answers
  `started` only when GitHub's answer names the assignee `Copilot`. A 4xx
  answer is `failed`. No answer, or a 5xx answer, is Not known: GitHub can
  have taken the call.
- Before the call, the script reads the assignees of the job ticket. When
  `Copilot` is an assignee already (round 2, or an assignment by hand), an
  answer that names `Copilot` cannot show a new start. So the script
  answers Not known and makes no call. A read that fails is Not known too.
  A remove-then-add of the assignee is not proven safe, so the factory does
  not do it (SF-WORKER-START-GITHUB-1).
- The token is a fine-grained personal access token that the owner makes.
  It is for the target repository only. It has the permissions that
  GitHub's page names for an assignment to Copilot: read of metadata, and
  read and write of actions, contents, issues and pull requests
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
  read 2026-12-15). The owner picks its expiry date.
- **The environment (the security pass of review round 1).** The owner
  keeps the token as the secret `FACTORY_COPILOT_START_TOKEN` of the GitHub
  Actions environment `factory-copilot-start` of the target, never as a
  repository secret. Any account with write access can read a repository
  secret (section 14.5). A model worker can push a workflow to its own
  branch: the Claude builders through the App's Workflows write, the
  Copilot cloud agent with no approval of its workflow runs. With the token
  it could act as the owner: post the owner's signals (the pause, a release
  stop, the owner fields of the merge proof), and merge where the owner can
  bypass a rule. That is a merge outside the guard (CLAUDE.md hard rule 12).
- The environment allows only the default branch: its deployment branches
  are "Selected branches and tags", with one rule of the type branch, the
  default branch. Only the job `start` references it, and only its last
  step gets the token, as `GH_TOKEN`. The job `check` has no environment
  and no token. The job's own `GITHUB_TOKEN` gets `contents: read` only.
- GitHub's page says: "Secrets stored in an environment are only available
  to workflow jobs that reference the environment". "Selected branches and
  tags: Only branches and tags that match your specified name patterns can
  deploy to the environment". The rule is matched against the run's
  `GITHUB_REF`. It does not say in words that a job of another branch gets
  no secret (Deployments and environments,
  https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments,
  read 2026-12-15). So that is not verified:
  SF-COPILOT-AGENT-START-TOKEN-PROBE-1 measures that a workflow on a job
  branch gets no secret. An `issues` event runs on the default branch
  (section 14.5), so the start itself passes the rule.
- "By default, administrators can bypass the protection rules" (same page).
  A worker with the owner's admin rights can change the branch rule. So the
  same wait as for the key of the merge GitHub App applies while a work type
  on the PC is on (SF-WORKER-ADMIN-TOKEN-1; The merge identity, above).
- **A private target on GitHub Free.** "If you are using GitHub Free,
  environment secrets are only available in public repositories" (same
  page). There the token has no safe place, so the Copilot cloud agent
  cannot start with no PC on that target. A public target, or GitHub Pro,
  Team or Enterprise, has environments.
- **How the factory knows.** The factory cannot read the owner's GitHub
  plan. It reads the environment itself, through the boundary
  (`Get-SfCopilotStartEnvironmentState`): the environment, its branch rules
  (GitHub REST "Get an environment" and "List deployment branch policies",
  read 2026-12-15), the secret of the environment, and a repository secret
  of the same name. The pages list no answer for an environment that is not
  there; the factory reads HTTP 404 as missing, which is not verified.
  `Get-SfCopilotStartEnvironmentDecision` says ready, missing or not-known.
  An environment that exists with that rule shows that the plan has
  environments. The readiness line **Copilot start** (section 13) says
  Missing with each reason, and names the private-repository limit when
  the target is private. The owner's steps are docs/owner-actions.md,
  action 17.
- **What the bootstrap writes (SF-COPILOT-AGENT-START-BOOTSTRAP-1).** When
  the Copilot cloud agent is on in the registry (`Test-SfCopilotAgentOn`,
  the rule of the readiness line too), the bootstrap reads the environment
  with the same boundary read. It writes the workflow only when the
  decision is ready (`Test-SfCopilotStartWorkflowAllowed`, inside
  `Get-SfCopilotStartWorkflowPlan`). Then the pull request holds:
  - `.github/workflows/factory-copilot-start.yml`;
  - the start, status and stop scripts of the work type, from
    `Templates/bootstrap/work-types/copilot-coding-agent/`, at the paths
    that the catalogue names;
  - the module copy in `.factory/module/`, as for the GitHub Actions
    coordinator (section 14.5).
  When the decision is missing or not-known, or the read threw, the pull
  request holds none of them. Your actions then gives the words of the
  readiness line Copilot start and the steps for the token. A module copy
  that the plan cannot make (no factory source, and no copy in the target)
  also writes none of them. It does not stop the bootstrap when the GitHub
  Actions coordinator is off. Your actions then says that the module copy
  is Not known, why, and that the owner corrects the factory clone. A line
  about the module copy names only the parts that run it: the GitHub
  Actions coordinator, the Copilot start workflow, or both.
  `Test-SfCopilotAgentOn` asks only whether the entry is on, not whether
  it is usable. The catalogue entry is on and to-prove, and the owner
  proves it with a real start, so the files must be there first. The
  workflow starts a worker only for a start record of a coordinator, and
  the coordinator writes one only for a usable entry. A workflow or a script that the target has
  is never changed. When its text is not the template's, Your actions says
  so. The factory never asks for the token and never reads it: the owner
  makes it and puts it in the environment secret.
- **Who added the label.** An account with the triage role can add a label.
  So the first job, `check`, has no token. It runs
  `Test-SfCopilotStartSender` on the settings file of the checkout, with
  the login that the event names as the sender
  (`github.event.sender.login`). Only an owner or the login of a
  coordinator source lets the job `start` run. Any other account
  gets a green run that starts nothing. No settings file, or no sender, is
  Not known, and the run is red. That the `sender` of an `issues: labeled`
  event is the account that added the label is not verified from GitHub's
  page in this item (SF-COPILOT-AGENT-START-TOKEN-PROBE-1 measures it).
- **A red run when the start is not done.** The step ends with exit code 1
  when the start failed or is Not known, so the owner sees a failed run in
  GitHub Actions. A run with nothing to start is green. A Not known start
  writes no end record: the time limit of the work type ends the wait
  (section 14.3). When GitHub answered a call of the run with HTTP 401, the
  log says that the token can be expired or missing. With no `GH_TOKEN`
  (a secret that is not set), the run makes no call and is red. The log
  never shows the token.
- **The risk that is left.** An account that can change the environment
  (an admin) can read the token, as for every environment secret. Whether
  the token can pass a rule of `main` that the owner can bypass is not
  verified (SF-COPILOT-AGENT-START-TOKEN-PROBE-1).
- Each comment of the command (the claim, and an end record with `failed`)
  then carries the owner's account, which the coordinator accepts for a
  builder (`Test-SfWorkerEndAuthor`).
- The workflow reads no pull request and no issue text. The event gives it
  only the issue number and the login of the sender. An owner's label with
  no new start record starts nothing.
- One run at a time for each job ticket: the workflow's `concurrency` group
  names the issue, and a run in progress is never cancelled.
- The factory warns before the token expires. Whether GitHub gives a
  workflow a read of the expiry date is not verified. If it gives none, the
  owner enters the date in the settings file. Neither is built
  (SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1).

Why (the owner's reasons of 2026-12-15):

- One path for each lane. The GitHub Copilot lane stays in GitHub, and the
  Claude lane stays in Anthropic's cloud.
- One way to build and test, not two.
- A token for one repository is narrower than Claude's connected GitHub
  access, which reaches every repository that the owner granted.

What is not proven or not built:

- That a fine-grained token from a workflow can make the call. GitHub's
  page says that the agent tasks API "only supports user-to-server tokens"
  (same page, read 2026-12-15). A personal access token is one of those, by
  that page; no run is measured (SF-COPILOT-AGENT-START-TOKEN-PROBE-1).
- Whether the limit of the REST page applies to the assignment. The page
  says that "Start a task" is "only available to users with a Copilot
  Business or Copilot Enterprise subscription"
  (https://docs.github.com/en/rest/agent-tasks/agent-tasks, read
  2026-12-15). The factory makes the assignment call, not that call. Not
  verified (SF-COPILOT-AGENT-START-TOKEN-PROBE-1).
- A label from the GitHub Actions coordinator starts no run: it writes with
  `GITHUB_TOKEN` (The identity of a builder on a runner, above). So this
  start needs the cloud scheduled task coordinator today. The GitHub
  Actions coordinator is the coordinator of an owner with only GitHub
  Copilot (section 3a), so that owner's builder does not start yet. A
  candidate way, not verified: the coordinator sends `workflow_dispatch` to
  this workflow
  (SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1).
- The workflow runs on `ubuntu-latest`. On a private target that uses the
  included GitHub Actions minutes, which a private target must not depend
  on (SF-COPILOT-AGENT-START-PRIVATE-MINUTES-1).
- The click path of GitHub's page for a fine-grained token is not read
  in SF-COPILOT-AGENT-START-BOOTSTRAP-1: the page was not reachable from
  the build session. docs/owner-actions.md, action 17, says so
  (SF-COPILOT-AGENT-START-TOKEN-STEPS-1).
- A bootstrap pull request that an earlier run opened before the
  environment was ready lacks the Copilot start files. The next run then
  says that the bootstrap did not make it
  (SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1).
- A round 2 builder of the Copilot cloud agent does not start while
  `Copilot` is still an assignee from round 1: the script answers Not known
  (above). How a round 2 starts is SF-WORKER-START-GITHUB-1.
- The PC start (choice A) is only an opt-in for an owner who turns PC
  builders on. The PC command does not run the scripts of this work type
  (SF-WORKER-START-GITHUB-1).

**The check before a job starts** (`Get-SfWorkTypeScriptProblem`). The check
reads each registry entry that is on and that gets a start record: a
builder, a reviewer or a security reviewer.

- It refuses, by name, a script path that is not a `.ps1` file under
  `.factory/`.
- It refuses, by name, a script that is not a file on the default branch.
  A path compares with its case, as git does.
- `Test-SfFactoryReady` shows it as the line "Work-type scripts": Passed,
  Missing with each work type and path, or Not known when the registry or
  the file list was not read (section 13).
- The bootstrap says the same in Your actions (section 13).
- The coordinator uses the same rule before each worker start, for the one
  entry that does the start (`Get-SfWorkTypeEntryScriptProblem`; section 5,
  The scripts check before a worker start). A missing script makes the job
  wait for the owner, and no start record is written
  (SF-WORKTYPE-SCRIPTS-GATE-1).

## 8. Versions

Every OPEN item has a target version, one line in its file:
`> **Version** | 1.1.2 |`. The decider proposes it with a reason; the owner
approves or changes it at intake. A done item needs no line: the app finds the
release tag that holds its merge ("Shipped in 1.1.0"; "Before 0.2.0" for items
closed before the first tag).

**The version being worked on** is `versionInWork` in the settings file: a
version x.y.z, or null when no version is in work. The owner sets it. The
merge proof reads the item's version line from the item file that the job
ticket names, on main at `mainHeadCommit`, never from the pull request's
branch (SF-MERGE-PROOF-2). An item file with no version line has no
version, and may merge. A version line that is not x.y.z is Not known. Two
version lines are Not known. A line inside a fenced code block is not read.
While `versionInWork` is null, only items with no version may merge. The
guard says Not known for the others until SF-GUARD-VERSION-NONE-1 gives them
their own refusal. The issue text can be edited, so the item file it names
is bound to the pull request: the pull request must add or change that file,
because it closes the item. A pull request that does not, or that renames or
removes it, gives Not known. No job ticket writer names the path yet
(SF-JOB-TICKET-ITEM-PATH-1).

| Kind | When |
|---|---|
| Patch (1.1.x) | a security fix or a bug fix; no new step for the target's users; no change to stored records |
| Minor (1.x.0) | anything new the target's users see or do (a screen, a step, new scope), or a step after the update |
| Major (x.0.0) | drops support, needs a new install, or breaks stored records; never proposed, always the owner's decision |
| No version | release note "none" (CI, tests, the ledger, tools); ships with the next release and never holds one |

- When: a security High, or a defect that reaches the target's users, goes
  into the version being worked on; all else into the next version of its kind.
- Must or May: a Must item holds the release; a May item ships if done, and
  otherwise moves to the next version by itself at the Release press.
- Balancing: a version never goes past its limits; overflow goes to the next
  version of the same kind, in priority order, and intake says why.

| Limit for each version | Patch | Minor | Why |
|---|---|---|---|
| Must items | 15 | 30 | small enough to check and roll back |
| How often, about | weekly | every 3 to 4 weeks | |
| Items that owe a paid test (a test that costs money, named in the settings file) | 1 | 1 | a paid test spends a budget the owner sets |
| Items that need a security pass | 4 | 4 | each costs one more review |
| Must items in one area | 3 | 3 | changes do not pile onto one file |

The limits are defaults in the settings file, and each target changes them as
the factory learns. The first defaults came from one real repository's
measured throughput: 46 items closed in five days between two releases. The
mock-up showed that a limit of 4 risky-path items stretches the plan to many
versions; the first real pass shows whether it needs raising.

First pass, when the factory goes into an existing repository: the rule runs
over every OPEN item of the target, with the same limits, giving a chain of
versions. The
owner approves it as one table; then the version lines go in. From then on,
intake proposes the version of each new item.

## 9. Releases

Steps 1 to 5 are the factory's checks. Step 6 and the steps after it are the
target's own release workflows. The target's settings file names each one,
and says who starts it.

| Step | What happens | Who |
|---|---|---|
| 1 | `CI result` passed on the head of main | checked |
| 2 | Release security scan of last tag to main, record committed: Claude Security at medium, or the target's own code scanning, as the work-type registry says | the owner, in his own session |
| 3 | No open code scanning alert in each repository the settings file names | checked |
| 4 | Every item closed since the last tag has its release note line | checked |
| 5 | Every Must item of the version is DONE | checked |
| 6 | The target's release workflow, named in its settings file | the owner presses it |
| 7 and after | Each later release workflow the settings file names, in order | as the settings file says |

One example is a target that publishes a copy to a second, public repository.
Its settings file can name four later steps:

1. A workflow copies the tag into the public repository and opens a pull
   request there.
2. The public repository's CI runs on that pull request.
3. The owner merges that pull request.
4. A workflow tags and publishes the public release.

A target with one repository names no later steps. The Release button in the
app cannot be pressed while a check fails or is not known.

The per-target settings file holds what is special to a target. It is
`.factory/settings.json` in the target, with the schema `target-settings`. It
holds:

- its risky paths, and when the security pass and the layer-2 scan are needed;
- the version limits, and what a paid test is;
- its CI runners;
- its release workflows, which release steps apply, and any second
  repository;
- the builder share for later versions (section 4b);
- whether the factory merges by itself (section 12);
- who makes the merge call: not decided, the coordinator cloud scheduled task, the Azure
  Functions app, or the owner's merge command (section 5);
- the spend limits (CLAUDE.md hard rule 7);
- the trusted sources: the GitHub login and GitHub App of each account whose
  comments count as the coordinator, the reviewer, the security reviewer,
  the layer-2 scan record, the test record and the decider (section 5;
  section 6, How the coordinator reads the decider's answer). A comment
  from any other account counts for nothing;
- the `testRecord` section (section 5, The test record). With the section,
  the guard asks for a test record; with no section, the check is off. The
  section holds the paths that need no test record,
  `testRecord.notNeededPaths`. With the section and no list, each job needs
  a test record. The section also holds the test command
  (`testRecord.testCommand`) and the patterns of the test files
  (`testRecord.testPaths`), which the test record workflow reads from main
  (settings version 6; section 5, What writes it);
- `gamingCheck` (section 5, The gaming answer): true switches the gaming
  check on. With no field, or with false, the check is off;
- `complexity` (section 4, The job facts; SF-JOB-FACTS-1): one entry for
  each complexity, `simple` and `complex`. Each entry holds the definition
  that the decider reads (`definition`) and the places where a builder of
  that complexity may run (`runsOn`; section 7). SF-ROUTE-PATHS-1 adds the
  path, and SF-MODEL-CHOICE-1 the model and effort, to the same entries;
- the lock issue of the coordinator cloud scheduled task: one issue for each target, which
  holds the claim comments of the lock (section 5);
- the Azure region of the Azure Functions app, when the coordinator or the
  merge call uses it (section 5);
- the owners: the GitHub accounts whose labels on the control issue count
  (section 4, The control issue);
- the control issue: the issue whose labels pause the factory and stop
  merging for a release, or null until the owner names one (section 4);
- the version in work, x.y.z, or null when no version is in work (section 8);
- the pin of the factory release, `factoryVersion` and `factoryCommit`: the
  version of the release that the factory runs for this target, and the
  commit of its tag (sections 14.8 and 15; not in the schema yet,
  SF-FACTORY-RELEASES-1);
- the feedback sources of the outer loop: each place that the factory reads
  after a merge (section 3b; not in the schema yet, SF-OUTER-LOOP-1).

Which tool fills each role is not in this file. The work-type registry holds
each role choice (section 7). The reader does not know the coordinator, so a
separate check reads the registry's coordinator choice with this file. The
coordinator cloud scheduled task needs the lock issue. The Azure Functions app needs the
Azure region.

A path pattern names a file or a folder from the root of the repository, with
/ between folders. A pattern with no `*` and no `?` matches that path and
every path under it. The reader refuses a pattern that cannot match a path,
and says how to write one. The reader also refuses a pattern that holds `!`,
`{`, `}` or a comma (settings version 10; section 7, When a Paths entry is
risky). The factory reads these characters as plain text, so the pattern
matches only a path that has the character in its name. The owner writes one
path pattern for each path, such as `src/a/**` and `src/b/**`. If a real path
holds one of these characters, the owner writes `?` in its place. A pattern
with a `?` does not cover the paths under it. So a pattern for a file ends
with the file name (`docs/a?b.md`), and a pattern for a folder must end with
`/**` (`infra?old/**`). The rule is the same for the four lists:
`risk.securityPassPaths`, `risk.layer2ScanPaths`,
`testRecord.notNeededPaths` and `testRecord.testPaths`. One function answers
"is this path risky" for the whole factory, from this file and the floor of
risky paths (section 5, Merging).

The reader fills a default only where this document names one:

- the version limits (section 8);
- a builder share of 1 (section 4b);
- one repository with no later release steps (above);
- the merge call: not decided (section 5);
- each definition of `complexity`, and its places: the PC, a GitHub-hosted
  runner and Anthropic's cloud for simple, and the PC and Anthropic's cloud
  for complex (section 7; the complex default changed on 2026-12-15 in
  settings version 8, SF-ROUTE-BUILDER-HOST-1; a file of version 2 to 7
  keeps the PC only). The definitions are the text of the schema's
  defaults.

Every other setting is required. For those settings, the default of design
rule 10 comes from the bootstrap: it reads the target or asks the owner
(section 13), and writes the value into the file. The reader refuses a file
with a schema version it does not know, or with a required setting missing.
It names each reason. A refused file is not known, so the jobs of that
target wait for the owner.

## 10. Proving it: the sandbox

| Repository | Role |
|---|---|
| `software-factory` (public) | the factory itself and its tests |
| `factory-sandbox` | a small practice project: a few PowerShell functions with Pester tests, a quick CI on GitHub-hosted runners (a minute or two a run), about 20 made-up items in the factory's item format, its own GitHub App and cloud scheduled tasks |
| `factory-sandbox-public` | plays the public repository, to prove a release across two repositories |
| `factory-sandbox-new` | an empty repository (made 2026-11-29 with the owner's approval), to prove the bootstrap into a new project |
| the first real target | not touched until cut-over; a small target first (section 12, The order of the real targets) |

The three sandbox repositories were made private. The owner made
`factory-sandbox-public` public on 2026-12-15 (SF-ACTION-BUILDER-SANDBOX-1),
and the first end-to-end run uses it (section 14.5). The owner made `software-factory`
public on 2026-11-29 (`docs/owner-actions.md`, Done). That changes two things
for the factory's own repository (SF-SECURITY-REVIEW-1, SR-15):

- A pull request from a fork can start the factory's CI. The owner set fork
  pull request workflows to "Require approval for all external contributors",
  so such a run waits for his approval. The CI has a read-only token and no
  secret (`.github/workflows/ci.yml`).
- Any GitHub account can open an issue and comment on one. The factory
  repository has no settings file and no coordinator workflow. So no factory
  part reads its issues as jobs, and a stranger's issue starts no run.

Stages, each passing before the next:

0. **The bootstrap (section 13):** into `factory-sandbox` as an existing project (its own code, CI and items stay as they were; its CI still passes) and into `factory-sandbox-new` as a new project; a second run changes nothing; a run with only Claude Code, and one with only GitHub Copilot, each set on only the work types that tool has, and each has a tool for every role (section 3a) or stops and names the role that has none. Every later stage runs on the sandbox the bootstrap made, so each flow proves the bootstrap too.
1. **Pieces (probes), each with a pass test:**
   - the GitHub App merges at a named commit, is refused when the head moved, and sets labels;
   - cloud scheduled tasks as coordinator: a label and a pull request event each wake it; the last CI job's label wakes it; it merges at a named commit and is refused when the head moved; two events at once do not both act on one job; the hourly run picks up a missed event; one version of 15 items stays inside the limits (all six pass, or the coordinator is the Function);
   - the coordinator starts the decider workflow, and the answer comes back through GitHub from the decider GitHub App (section 5, The decider's identity; SF-DECIDER-SOURCE-1); the same with GitHub Copilot CLI as the model (to prove: that its answers stay inside the fixed set);
   - a Claude cloud builder as a cloud scheduled task and through Managed Agents builds one item to a pull request; the cheaper one that works is used;
   - the Claude Code GitHub Action builder, the second choice of Claude builder since 2026-12-14, builds one item to a pull request on a GitHub-hosted runner, and its push starts CI (SF-ACTION-BUILDER-1); the same builder on a builder-only single-use runner that holds no credential of the owner and never runs CI (SF-SELF-HOSTED-BUILDER-SANDBOX-1); a Copilot cloud agent job on one ephemeral builder-only runner (two runs measured on 2026-12-14; SF-COPILOT-RUNNER-PROBE-1); the install writes the builder setup from the target's CI files and proves it with one trial job (SF-BUILDER-SETUP-FROM-CI-1); the starter that makes one fresh runner machine for each job (SF-BUILDER-RUNNER-STARTER-1); a probe shows that it cannot change a setting, a rule or a secret of the target (SF-ACTION-BUILDER-SANDBOX-1); the Copilot cloud agent starts with no PC (SF-COPILOT-AGENT-START-NO-PC-1);
   - the review bake-off: the cloud scheduled task reviewer and the PC reviewer review the same branches (past branches with known findings, and branches with defects put in on purpose); pass only if the cloud scheduled task finds every MUST FIX the PC reviewer finds and invents none; otherwise the owner decides again where the Claude reviews run (decided 2026-12-30: in Anthropic's cloud, section 12); Copilot code review and a Copilot CLI reviewer review the same branches against the same pass rule, and each one that passes becomes a reviewer choice for an owner with no Claude (section 3a); Copilot code review is proven on a draft pull request, with its `Verdict:` line mapped by the fixed rule of section 5; its effort level is a choice of the owner, and the result at Max and at Adaptive is advice (decided 2026-12-30, section 12); a Copilot CLI reviewer with the security-review skill is tried as the security reviewer;
   - assigning an issue starts the Copilot cloud agent;
   - Copilot CLI on the PC builds a job to a branch that passes the same review and CI;
   - the app reads GitHub and the coordinator health;
   - a GitHub Actions workflow as coordinator (the five probes of section 14.5: probes 1, 2, 3 and 5 passed in SF-ACTIONS-HOST-1; probe 4 is SF-ACTIONS-HOST-MERGE-1);
   - the PowerShell Gallery module installs on a clean Windows 11 PC, a Mac and an Ubuntu PC after PowerShell 7 and `gh`, and the probe records every dialog, the PowerShell Gallery's untrusted repository prompt too (section 14.6, SF-INSTALL-CLEAN-PC-1).
2. **Flows, end to end:** intake to merged; a feature of 4 children from design to feature review (section 4a); sent back by review; CI fails; 3 rounds then waits; main red stops merging; pause; two events at once; a day with the PC off; a version fills and overflows; a full release to `factory-sandbox-public`.
3. **The decider measured** on a read-only copy of a real repository's done items whose outcome is known.
4. **The app** pointed at the sandbox through its repository picker.
5. **Cut-over** to the first real target, chosen by the owner: the bootstrap puts the factory into it, then a first batch of 10. The first real target is small, and it starts from a design (section 12, The order of the real targets). A large target of the owner comes only after the factory works the small one.

Three pieces of section 3b are part of stage 1, because the first end-to-end
run needs them (section 14.10): what "done" means (SF-DONE-MEANS-1), the
test that fails before and passes after (SF-FAIL-BEFORE-PASS-AFTER-1) and
the gaming check (SF-GAMING-REVIEW-1). The outer loop and the memory loop
get their own sandbox runs after the scope freeze ends (SF-OUTER-LOOP-1,
SF-MEMORY-LOOP-1).

Done when: the bootstrap put the factory into a new and an existing sandbox repository with no hand edits; 10 items go from intake to merged with every gate; the app was closed
and reopened mid-batch and every job carried on; with the PC off for a day, cloud
jobs still started, finished and merged; the batch merged more than it filed; the
owner was asked things only through Your actions; every OPEN item has a version
and none is past its limits; one release went through the Releases page.

### How the factory's own CI runs the tests (SF-CI-FAST-1)

This is about the CI of this repository, not about the CI of a target. The
owner's target is a CI run of less than 5 minutes.

- **One share of the tests for each job of a matrix.** GitHub and Playwright
  document this shape. Each job makes the split from the commit alone, and the
  last job, `CI result`, passes only when every share passed.
- **The split uses measured times,** from `tests/test-timings.json`. That file
  is in the repository, so every job reads the same times. It becomes old, so a
  run gives a warning when it no longer fits. New times are made
  with a tool from the logs of several CI runs, and the tool leaves out a job
  on a slow machine (SF-CI-FAST-TIMES-1).
- **The cut stays at the file.** Only a very heavy file runs in parts.
- **More work on each machine first, more jobs last.** A job runs one group of
  tests for each of its 4 processors, and the analyzer runs beside them. The
  same rule is used on a PC and in a cloud session. Each job more takes a place
  from another pull request, because GitHub limits the jobs that run at once.
  Each system has 7 shares since SF-CI-FAST-TIMES-1. With 4 shares, 7 of 8
  measured runs took more than 5 minutes, and a slow machine made the longest
  ones. A run has 16 jobs, and a Free account has 20 at once
  (https://docs.github.com/en/actions/reference/limits, read 2026-12-28). So
  two runs at the same time wait for each other (SF-CI-OVERLAP-1).
- **Pester stays at 5.9.1, with the factory's own runner.** Run.Parallel of
  Pester 6 is marked experimental.

The sources, the measurements and what is not measured are in
[SF-CI-FAST-1](backlog/sf-ci-fast-1-a-whole-ci-run-takes-under-5-minutes.md).

## 11. The Software Factory app

Decided 2026-11-29 from SF-ARCH-REVIEW-1 (the owner can reverse it; section
14.6): the app's first home is a page on the owner's PC. `Start-SfApp`, from
the factory's PowerShell Gallery module, serves `src/app` on 127.0.0.1 only.
The Claude artifact stays a second home. Both show the same page from the
same code.

Window title: "Software Factory · <repository>". The app reads GitHub and the
coordinator, and writes the owner's actions to GitHub. Today it writes two:
pause, and remove the pause (Owner actions, below). The other actions
(approve, decide, set a version, send back) are not built
(SF-APP-ACTIONS-1). Until then, the owner does them on GitHub. The app shows
no notification yet (SF-APP-NOTIFY-1).

Your actions is the one place where the owner does the three things of
section 3b: he says what "done" means when the decider is not sure, he says
yes or no to a proposed rule, and he answers a judgement question. Each one
is in plain words. A judgement question has plain choices and a
recommendation. The app shows no code and no diff to approve. These three
are not built (SF-DONE-MEANS-OWNER-1, SF-MEMORY-LOOP-1,
SF-JUDGEMENT-QUESTIONS-1).

The Claude artifact needs Claude. That an artifact
installs as a desktop app is not verified (SF-ARCH-REVIEW-1). The factory
runs the same without the app (design rule 1): the owner can act on GitHub
directly. The page of `Start-SfApp` needs no Claude (SF-APP-ANY-1).

**How the app reads (SF-APP-1).** The app reads through one data interface
in `src/app/external/`, and the rest of the app is plain functions. The
interface has three sources:

- The snapshot source reads a snapshot file (schema `app-snapshot`). The
  tool `tools/Export-SfAppSnapshot.ps1` reads the target with `gh` and writes
  it. A snapshot shows GitHub at its read time, and Connections shows the time
  of each read.
- The server source reads the same snapshot from `Start-SfApp`, built fresh
  for each read (The local server, below; SF-APP-LOCAL-1).
- The demo source reads the example data of the demo mode, and reads nothing
  from GitHub (The demo mode, below; SF-APP-DEMO-1).

How an installed artifact reads GitHub itself is to prove (SF-APP-PROBE-1). A
fourth source comes then. No code stands in for it.

**The first view (SF-APP-FIRST-LOAD-1).** Not known means that a read
failed or could not run. A read that still runs is not unknown. So, while
the first read runs, the page says what the app reads:

- Start-SfApp: "Start-SfApp reads GitHub". Measured 2026-12-10 in
  `factory-sandbox`: the read of 18 job tickets took about 15 seconds.
- The snapshot file: "The app reads the file beside the page".
- The demo: "The app reads the example data", under the notice of the demo.

The first view has no amber, and it never says "Not known".

- Every read that the page fetches has a time limit of 130 seconds. The
  load of the demo's script has the same limit.
- Start-SfApp stops a request at 120 seconds and answers HTTP 504. That
  answer usually comes first, and the page shows Not known with "The answer
  was HTTP 504."
- Start-SfApp answers one request at a time. A request that waits behind
  another one can reach the page's limit first. Then the page shows Not
  known, and tells the owner to start Start-SfApp again.
- While the first read runs, a resize or a new screen in the address keeps
  the first view. The search says that the app reads the job tickets.
- The owner action is a write, and it has no limit of the page yet
  (SF-APP-ACTION-LIMIT-1).
- When the owner chooses another repository, the page shows the same words
  while that read runs. No job of the old repository stays, and an answer for an
  older choice changes nothing.
- At the limit, the page stops the read and shows Not known with why.
- When a read fails, the page shows Not known with the read that failed.
- When the page stops with an error before it shows a read, it shows Not
  known. It never keeps the first view.
- After a read failed, the search shows what it found in the reads that
  worked. It shows Not known, with why, for each read that failed
  (SF-APP-SEARCH-NOT-KNOWN-1). It says that nothing matches only of a read
  that worked. It also counts the job tickets whose item is Not known.

The first slice wrote nothing. SF-APP-LOCAL-1 added the pause, through
`Start-SfApp` only. The other owner actions come in SF-APP-ACTIONS-1.

The app reads the labels by the step table's own rule. One
fixture holds both readers to it (`tests/fixtures/job-labels.json`):

- Every `factory:` label except `factory:needs-owner` is a state label. A job
  with no state label, two, or one the step table does not know is in the
  group Not known.
- The round comes from the one `round:<n>` label, from 1 to 3. With no round
  label, the round is 1 at To sort, Ready, Merged and Stopped. At any other
  stage, or with another round label, the job is Not known.
- A job that waits for the owner stays at its stage, and the app marks it
  (section 5).

The snapshot reads the CI result runs of each pull request by the merge
proof's list rule (SF-APP-CI-READ-WORDS-1). One fixture holds both readers to
it (`tests/fixtures/paged-list/pages.json`):

- Each page of workflow runs or jobs must hold its list. A page with no list
  is a failed read, and the app shows the CI result runs as Not known.
- The count of items must be GitHub's `total_count`. Fewer or more items is
  a failed read.
- A run with no jobs yet gives an empty list. The app shows "None yet".

Connections says the time of the read one time, at the top. Each read is then a
row with Read, or Not known with the reason. A read of the source that fails is a
row too. The coordinator's health there is the time of the newest status comment. A record of the coordinator's own runs is SF-COORDINATOR-HEARTBEAT-1.

**The pages (SF-APP-DESIGN-A-1; the owner approved design A on 2026-12-31).**
The app has five pages, and the top bar names them. Each page has a list on the
left. What the owner selects in the list is open on the right.

| Page | The list | What is open |
|---|---|---|
| Jobs | Your actions, Problems, In work, Ready, Not known, and the merged jobs of the newest day that has one | The job view, or one problem |
| Backlog | The job tickets at To sort and at Ready | The job view |
| Releases | The version in work | What the owner does for a release, the values of the settings file, the steps, the newest merges |
| History | Activity, then the ended jobs by day | The job view, or the activity with the counts |
| Settings | Work types, Rules, Merge, Safety, Spend limits, CI runners, Repository, Connections, Pause, Appearance | The values of that part |

- **Simple first.** A job starts in a simple view. One control, Show
  details, adds the rest below it. Hide details and Escape close it. The control
  is only where it adds something that the owner sees, and today that is a job.
  Settings and Releases have none. A node test compares each page with its details
  and without them.
- A list of more than four values shows three, with its own button "Show all <n>"
  in its row. "Show fewer" and Escape close it.
- **No part that can only say "Not known yet".** A part whose data no snapshot
  holds does not show. Its open item adds it with the data
  (SF-APP-VERSIONS-DATA-1, SF-APP-REPO-DATA-1, SF-APP-TRENDS-DATA-1 and
  SF-APP-CONNECTIONS-DATA-1). The Backlog keeps one sentence: the app does not
  read the item files yet (SF-APP-BACKLOG-DATA-1), with how to add work. A value that the snapshot can
  hold, and that is not known now, still says Not known.
- **One event is one line.** A job's own merged pull request and the status that
  records the merge are one line in Activity.
- When nothing runs, the newest merged job is open. With no open job and no
  merged job, the page says how to add work.
- A number in the address is a job only on Jobs, Backlog and History. Another
  page opens its first part.
- A group with no row is not in the list. "Nothing waits for you" shows only
  when the app read the job tickets. When it did not, the list says Not known
  and why.
- Problems holds a row for each problem. A job whose state is Not known is in
  the group Not known only, and its job view says each thing that is wrong.
- The field Find a job is on Jobs, Backlog and History. It looks in all job
  tickets: name, item ID, number, pull request, state, builder, round and
  "risky path".
- The foot of the list says the age of the read, with "Read again". It says the
  pause only when that is On or Not known. A pause that is Not known has its reason: "Not read yet", or "Not read
  after the last action". The app does not read the pause by itself yet
  (SF-APP-PAUSE-STATE-1). A newest read that failed has a band under the top bar, with its
  reason, on each page.
- **The repository.** `Start-SfApp` and the demo have one repository, so the
  top bar shows its name as text. A snapshot file with two or more repositories
  gives a button there. It opens a dialog with their names only. The page
  offers no choice of a source: `Start-SfApp` reads GitHub, the demo reads its
  example data, and any other page reads the file beside it. More than one
  repository in `Start-SfApp` is SF-APP-MANY-REPOS-1.
- With no file beside the page, the page says "Start the app with Start-SfApp."
  and has one button, "Open a snapshot file". When there is a file that the app
  cannot read, the page also says why. No other text of the page says "snapshot",
  and no page has a line "Source: ...".
- The top bar holds the button Pause too. A band under it says
  that the factory is paused, and has the button Remove the pause.
- At 860 pixels or less, the page shows the list or what is open, never both.
  A button at the top goes back to the list, and so does Escape.
- A dialog, an opened line and an opened work type each have a visible way
  back, and Escape does the same.
- The page draws no control for a thing that it cannot do yet.
- **Names.** `docs/app-names.md` is the one list of names, each with its source.
  A node test fails when a wrong name of that list is on a page.

**Values that the app only shows (SF-APP-HONEST-1).** The app can change one
thing: the pause. Every other value comes from `.factory/settings.json` or
`.factory/work-types.json`, and the owner changes it with a pull request. So:

- Each part that shows such a value names the file, and says how to change it.
  No page shows the name of a field: it says nothing to the owner.
- Each field of the two files is on a page. A node test reads the schemas,
  changes each field, and finds the change on a page.
- A value that no code of the factory uses yet has "Not used by the factory
  yet" beside it. One list in the app names these fields. A node test finds
  the fields of both files that no code of the module reads, and holds the
  list to them. So the words go away when a part starts to use a field.
- The model of a work type says "Not used by the factory yet to start a
  worker" (section 7, The model is a label for now).
- **A row that says nothing does not show** (SF-APP-DESIGN-A-1). A value that is
  Not set or None, and that no code uses yet, has no row. The values of the test
  record check show only when the file has that check. A value that the factory
  refuses to miss always shows, and says so: the lock issue, the Azure region and
  the public repository, each when a coordinator, the merge call or a release step
  needs it. The first two also show when the registry was not read. A value that is
  Not known always shows.
- An optional field that the file leaves out says "Not set". Words after it
  say what the reader's default does. A required field
  that is missing, and a value of a wrong form, says "Not known".

**A job that is ready to merge (SF-READY-TO-MERGE-1; picture approved by the
owner on 2026-12-31).** The guard allowed the merge, and the owner makes the
merge call. The job has no label "Waits for the owner", because the guard
refuses a job with that label. The app reads `ownerMerge` (section 4):

- Your actions lists the job with "Ready to merge" and the command. The job
  view shows "Your action" directly below the five steps (One job from
  its start to its merge, below): "Ready to merge. The reviewer says SHIP and
  CI result passed on commit <short>.", then "Open PowerShell 7 in your folder
  of the factory (software-factory). Paste the command and press Enter.", and
  the button "Copy the merge command". The folder is named because the path in
  the command starts there.
- One rule says which jobs wait for the owner, on each screen and in each
  count: the job ticket is open, and it has the label "Waits for the owner" or
  an `ownerMerge` that counts. A command that is Not known counts too, because
  the owner must look at it.
- The app shows this only while the job ticket is open and at CI, nothing else
  waits for the owner, and `ownerMerge.commit` is the head commit of the pull
  request in the same snapshot. With another head commit, the app shows
  nothing: the answer is old.
- The command comes from a comment, so the app does not trust its text. The
  snapshot takes the status comment only from a coordinator source. The app
  then checks the whole command: the exact form, the repository of the
  snapshot, the job and the pull request. The pull request is the job's own
  one, as the snapshot names it (below), never one that only says that it
  closes the job ticket. It offers a copy only when all of
  them agree. If not, or when the pull requests are Not known, it shows
  "Ready to merge: Not known" with the reason, and no command. It then tells the
  owner not to merge on GitHub, because no guard checks that merge, and to read
  again.
- When the browser refuses the clipboard, the panel shows the command in a
  field, selected, so the owner can copy it by hand.
- The app does not read the label `ready-to-merge`. Anybody with write access
  can set a label.
- The app runs no command and makes no merge call.

**A read wait in the app (SF-READ-WAIT-TIME-1).** A job whose status comment
has the read wait mark (section 14.1) is in Problems and in the job view, with the reason of the status comment. The
reason says which read failed, since when, and that the job goes on by itself.
The job is not in Your actions, and it has no mark "Waits for the owner": Your
actions holds what the owner must do, and here the owner does nothing. A job
that also has the label "Waits for the owner" is in Your actions too. If its
status comment shows that wait (`needsOwner` true), Your actions gives that
reason, and Problems does not show the read wait. If not, the reason is not
found yet (section 5, A wait whose reason needs the guard), and Problems shows
the read that fails. A closed, merged or stopped job shows no read wait. A job
that waits because its title has no item ID (section 4) shows none too: the
hourly run does not look at that job, so the mark can be old.

**One job from its start to its merge (SF-APP-ONE-JOB-1).** Decided
2026-12-31: the owner approved a picture. The job view is the one place to
follow a job. Its simple view has these parts, in this order:

- **The name** of the job, its state, its number and its item ID.
- **The five steps:** Sort, Build, Review, CI, Merge. The state label gives the
  present step. The steps before it are done. Three boxes carry an answer:
  Review says SHIP or FIX FIRST, CI says Passed or Failed, and Merge says Merged.
  **An answer counts only on the head commit** of the pull request, or on the commit
  that merged. For another commit the box says that a new review or a new CI run is
  needed. With no head read it says Not known. A CI result run on the head goes
  before the older status comment. Merged needs the merged pull request, or the
  merge record when no pull request was read. The label alone is Not known, and it
  shows as a problem. The security pass follows the same rule.
  FIX FIRST and Failed stay in their box while the builder works again. A stopped
  job shows its last answers as last answers, never green. If the job waits for the owner,
  the present step has the warn colour, also at Merged. The step Merge has it
  when the job is ready to merge (above) too. A job whose state is Not known has no marked step, and
  the page says Not known.
- **What is wrong**, when the state or the status of the job is Not known, a
  read fails, or the labels and the status comment do not agree.
- **Why the job stopped**, for a stopped job: the reason of the status comment.
- **Your action**, when the job waits for the owner. For a job that is ready
  to merge, it is the box with the button "Copy the merge command" (above).
- **The worker now:** which worker runs, since when, its session link, and
  what happens next. When nothing waits for the owner, it says so. It says so
  only when the labels give one state and the app read the status comment. A
  job whose state is Not known (two state labels, or no round label) has no
  next step there: the page says what is wrong with the labels. At CI it also
  needs the field `ownerMerge` of the status comment, which says if the merge
  waits. If not, it says Not known. After the merge, or after a new commit, the
  merge waits for nobody. A worker whose state is Not known shows
  Not known. When the job waits for the owner and no worker runs, this part does
  not show: Your action says it.
- **What happened to this job:** one line for each event, newest first, with the local time of the PC. The line is short. A line with more has its own button, which opens and closes
  that line only: the findings, the tests, the commit, the model and the link. A
  finding has its impact in one narrow column, with its text beside it. A worker whose end or verdict is known has one
  line: its end, with its duration and its session link. A worker with no end
  has one line: its start, and if a session took the work.

**Show details** adds two parts below, and changes nothing above them:

- **Details:** the builder, the reviewer, the model asked for, the model used, the
  round, the CI runners, the risky path and the security pass. Each is there
  once. When the workers do not have the same model, the fact names each one.
- **On GitHub:** the job ticket, the pull request and the CI workflow run.

The owner removed the other facts on 2026-12-31. SF-APP-DESIGN-A-1 names each
one. The page still says when the labels and the status comment do not agree, in
What is wrong. It has no copy of either.

The events come from the comments of the job ticket that the snapshot reads
already. The snapshot holds them as `events` (`Get-SfAppJobEvent`):

| Event | What it comes from | Who must have written it |
|---|---|---|
| The decider sorted the job | the decider's answer (section 6) | a decider source |
| A worker started | the start record (section 7) | a coordinator source |
| A session took the work | the first claim comment of that worker (section 7) | an account that may end that kind of worker |
| An extra session opened | each later claim comment of that worker | the same |
| A worker ended | the end record, with its result and its `Tests:` line | the same |
| A review or a security pass gave a verdict | the record comment (section 5), with its findings | a reviewer or security reviewer source |
| A record is Not known | a record from one of these accounts that changed after it was made, or that the reader cannot read | the same |

- The factory's own readers read each record. So one rule says what counts,
  for the coordinator and for the app. A comment of any other account is
  never an event.
- The end of `CI result` and the merge come from the pull request of the job,
  not from a comment. Anybody can write `Closes #<issue>` in a pull request,
  so that text does not make it the job's. The snapshot names the pull request
  of each job by the coordinator's own rule (`Select-SfJobPullRequest`): from
  the branch `factory/job-<issue>` of the target itself, never of a fork, to
  the default branch. The history, the tables and the merge time use only that
  one. When it is Not known, the history says so. On GitHub also lists each
  other pull request with that text, and says that it is not the factory's.
  Before CI, a job with no pull request is normal. On GitHub then says that the
  factory opens one after the review (section 14.5).
- The app counts the findings of a verdict. When the report has the headings
  of the review-rules skill, it counts what must change, and names the
  rest apart. A finding with no impact makes the count Not known, never lower.
- The app reads the `CI result` of the head commit only. So the list does not
  show the `CI result` of an older commit.
- An extra session is not needed. Only the lowest claim starts the worker. A
  run whose claim lost does no work for that worker (section 7).
- Any text that a worker or a reviewer wrote is untrusted. The snapshot holds
  one short line of it, the page escapes it, and no link in it becomes a link.
- `events` is null when GitHub did not give the comments or when the settings
  file is not known. The factory then cannot tell who wrote a comment. The
  page says Not known.

**The session link.** The claim comment of a cloud worker can name its
session (section 7, Claude Code cloud scheduled tasks). The reader takes only
`https://claude.ai/code/session_<letters and digits>`, on the second line of a
claim that counts and that nobody changed. A job from before this change has
no such line, and the page then shows no link.

**The model of each worker (SF-MODEL-NEWEST-1).** The claim comment of a cloud
worker names the model that the session used at its start (section 7, The model
line). The reader takes it from a claim that counts and that nobody changed, in
the one form that the writer uses. The snapshot holds it as `model` in each
event of that worker.

- The details show two facts for the newest worker of each kind: the model
  asked for, and the model used. The model asked for is the field `model` of
  its work type in the registry, as it is now. The model used is Not known when
  the claim names none.
- **A change of model has one line.** The page looks at the job before: the
  newest earlier worker of the same work type, on another job ticket, whose
  model is known. When that model is another one, one line says which model
  that job used. The page compares only what the snapshot holds.
- The line of each worker in What happened to this job also names its model,
  when it is known. So the page shows the model of each round.

**The page reads again by itself (SF-APP-ONE-JOB-1).** This is true for the
source Start-SfApp only. A snapshot file and the demo do not change.

- The snapshot counts the pages that it asked GitHub for (`gitHubRequests`).
  GitHub lets an account make 5,000 requests in an hour, and the apps that act
  for that account share them (GitHub's page "Rate limits for the REST API",
  read 2026-12-31). The page uses at most half: it waits
  `gitHubRequests` x 3600 / 2500 seconds between two reads, and at least 30
  seconds. For 40 requests, that is 58 seconds.
- **The scope of that half:** one open page of one `Start-SfApp`, which serves
  one target. No part counts the requests of the account. Two pages use at most
  twice as much, and so do two targets. Together with the other programs of
  the account, they can then reach the limit of GitHub. The read then fails,
  and the page waits longer after each failed read.
- When no job is open, it waits 4 times as long, and at least 5 minutes.
- After a failed read, each wait is twice as long as the one before, up to 15
  minutes.
- The first read can fail too. There is then no view and no count. The page
  shows Not known with the reason, and it tries again after 1 minute, then
  after 2 and 4 minutes, up to 15 minutes. A page with no session does not try
  again: Start-SfApp refuses each of its reads.
- It reads only while the browser shows the page. When the page shows again
  and a read is due, it reads at once.
- One read runs at a time. No read starts while an owner action runs, or while
  the Pause part or the repository picker is open. After an owner action, the
  page reads as soon as the Pause part closes. It drops a read that ran at the same time as an owner
  action.
- The foot of the list says "Last read <n> seconds ago". The age is the age of what
  the page shows.
- A read that fails, or that knows less than the view on the page, does not
  replace that view. The page keeps the view with its age, and it says that
  the newest read failed, and why. When 3 such reads gave an answer, the
  page shows the newest answer, with its parts that are Not
  known. So one part that GitHub refuses does not keep the page old.
- The button "Read again" starts a read at once. When the last read is
  less than 30 seconds old, no read starts, and a message says so.
- A new view keeps what is selected, what is open, the place on the page, the
  focus and the typed text.

**The look (SF-APP-DESIGN-A-1).** The page follows design A: two quiet
surfaces, one type size for text, and thin lines between rows. One colour, amber, marks what waits for
the owner or is wrong. Green marks a check that passed. Blue marks what is
selected, a link and the one main button. There are no pill markers, no
drawings of the flow and no decoration.

- **Light, dark, or match this PC.** Decided 2026-12-31: Settings, Appearance has
  the three choices. The start is Dark, the look that the owner approved,
  whatever the browser says. Match this PC follows the browser, also when that
  changes while the page is open.
- The choice lasts to the next start. `Start-SfApp` has another port at each
  start, and `localStorage` is kept apart by port. A cookie is not (RFC 6265,
  section 8.5). So one cookie of the page, `sf-theme`, holds one word: `light`,
  `dark` or `pc`. Any other text counts as no choice. It has `SameSite=Strict`
  and lasts one year. The server does not read it and sets none. It holds no
  token (The local server, below).
- When the browser refuses the cookie, the choice works for the open page, and
  the page says that the next start is Dark.
- Every number and state on screen comes from the app snapshot. A part that
  no snapshot can fill yet does not show. The page never shows example data. The one exception is the demo
  mode (below), and it says so on every screen.
- A button for an owner action that the page does not have yet is disabled
  with the reason, or left out.
- A closed issue is history, not live work. It keeps the labels it had when
  it closed, because the coordinator steps no closed job. Only the start
  labels and `ready-to-merge` come off (section 7). So the
  open groups of Jobs, the Backlog and every count of open jobs show only
  open issues. A closed issue with a Merged or Stopped label shows as merged
  or stopped; any other closed issue shows in History as Closed, with its
  last labels said as history.
- The Content-Security-Policy of `Start-SfApp` loads no font from the web.
  The page asks for Source Sans 3 only when the PC has it, then Segoe UI or
  the system font (SF-APP-FONTS-1).

### The local server: Start-SfApp (SF-APP-LOCAL-1)

The artifact needs a Claude account. `Start-SfApp`, in the SoftwareFactory
module, serves the same page from the owner's PC. It needs no Azure, no
Claude account and no page on the web. It needs PowerShell 7, the module, and
`gh` signed in as the owner. So it works for an owner with only Claude and
for an owner with only GitHub Copilot.

`Start-SfApp -Repository <owner>/<name> [-Port <n>] [-Minutes 60] [-NoBrowser]`:

- It listens on `http://127.0.0.1:<port>/` only. It never listens on all
  addresses, or on a name such as `localhost` that can resolve to another
  address. With no `-Port`, it takes a free port that the system gives.
- At each start it makes two new random tokens of 32 bytes: a launch token
  and a session token. Both are good only while that run lasts.
- It opens the default browser at `http://127.0.0.1:<port>/#launch=<launch
  token>`. The token is in the fragment, so the browser never sends it in a
  request. It prints the address with no token.
- If the browser does not open, or with `-NoBrowser`, it writes the address
  with the launch token straight to the console, not through PowerShell's
  host output, so a transcript does not keep it. Measured 2026-11-29
  (PowerShell 7.6.10): a transcript did not record a line written with
  `[Console]::WriteLine`, and did record a `Write-Host` line.
- The page takes the launch token from the fragment, removes it from the
  address bar and the history (`history.replaceState`), and sends it once to
  `POST /api/session` in the header `X-Sf-Launch`. The server answers with the
  session token (schema `app-session`) and spends the launch token: a second
  use gets HTTP 403. A wrong launch token does not spend it. Another program
  that reads the address can use the token first. So when the server refuses
  the address, the page tells the owner to stop `Start-SfApp` and start it
  again (SF-APP-STALL-1).
- The page keeps the session token in `sessionStorage`, which belongs to one
  origin, so to one port, and to one browser tab. It sends the token in the
  header `X-Sf-Session` on every `/api/` request. The server compares it in
  fixed time. A request to `/api/` with no session token, or a wrong one, gets
  HTTP 403.
- No token is in a cookie. A cookie is not kept apart by port (RFC 6265,
  section 8.5), so another program that listens on 127.0.0.1 could collect
  it. The page has one cookie, `sf-theme`. It holds only the word of the look
  (Appearance, above), for one year. So each port of 127.0.0.1 can read that
  word, and nothing more.
- The page and its script need no token: they hold no data. Every data read
  and every write is under `/api/`.
- The Host header must be exactly `127.0.0.1:<port>`. Another Host gets HTTP
  403. This stops a web page that points its own name at 127.0.0.1.
- An Origin header, when a request has one, must be exactly
  `http://127.0.0.1:<port>`. A POST must have one. Another origin gets HTTP 403.
- It sends no CORS header, so a page from another origin cannot read an answer.
- It answers one request at a time, so no connection may hold it
  (SF-APP-STALL-1). It checks the Host, the Origin and the session token from
  the headers first. It reads a body only for a request that passed them,
  and only for `POST /api/action`. It reads that body with a size limit of
  4096 bytes and a time limit of 3 seconds. A body that does not come in time
  gets HTTP 408, and the action never starts. A request with a body that the
  server did not read gets its answer with `Connection: close`.
- An owner action does not wait behind a read (SF-APP-ONE-JOB-1). While the
  server builds a snapshot, it looks at the requests that wait. If one of
  them is an owner action that passed the checks, the server stops the read.
  The read gets HTTP 503, and the server does the action next. It stops
  nothing for any other request, and it never stops an action.
- It serves a fixed list of files of `src/app`: the page and
  `external/data.js`. Any other path gets HTTP 404. No path can reach another
  file.
- It stops after `-Minutes` (default 60, at most 480), and on Ctrl+C. It runs
  in the owner's PowerShell window and leaves no process behind.
- It answers each request in a second PowerShell runspace, with a time limit:
  120 seconds, and never past the end of the run. At the limit it stops the
  request, and the `gh` call in it ends. The answer is then Not known.
  The request's GitHub calls get the same deadline: a retry wait (section
  14.1) that would pass it is not made, and the read ends Not known first.
  Measured 2026-11-29 (PowerShell 7.6.10, Windows 11): a stop of a pipeline
  ended its running child process at once.
**Reads.** `GET /api/snapshot` builds the app snapshot (schema `app-snapshot`)
fresh from GitHub, with the same reads and the same code as
`tools/Export-SfAppSnapshot.ps1`. The reads live in
`src/SoftwareFactory/Private/external/` (CLAUDE.md hard rule 2). `gh` holds
the owner's GitHub sign-in, and the page never gets a token. When
`Start-SfApp` serves the page, the page reads this source. Otherwise it reads
the snapshot file, as before. The page shows Not known for a read that failed.

**Owner actions.** `POST /api/action` takes one JSON document (schema
`app-action`) that names one action from a fixed list. Each action is one
GitHub REST call, made through `src/SoftwareFactory/Private/external/`.
Version 1 has two:

| Action | The one GitHub REST call |
|---|---|
| `pause` | add the label `factory:paused` to the control issue: POST `issues/<n>/labels` |
| `resume` | remove the label `factory:paused` from the control issue: DELETE `issues/<n>/labels/factory:paused` |

- Any other action gets HTTP 400, and the server writes nothing.
- The control issue number comes from the settings file on the default
  branch, never from the request.
- Before the write, the server reads the account that `gh` runs as. If that
  account is not in `owners`, the server refuses and writes nothing.
- After the write, the server reads the labels and the issue events of the
  control issue again. It reads the pause by the merge proof's own rule
  (section 4, The control issue).
- The answer (schema `app-action-answer`) says done only when that read gives
  what the owner asked for. Any other read is Not known.
- The page shows the pause of that answer. It shows Not known before
  the first action, while an action runs, and after the owner applies a
  repository in the picker, also the same one. When the owner
  closes the Pause part before the answer, the pause stays Not known. When two
  actions ran at the same time, neither answer shows On or Off
  (SF-APP-PAUSE-STATE-1).
- An action with no answer counts as running for 250 seconds. Start-SfApp
  takes at most 123 seconds for one request (3 for the body, 120 for the
  work). So 250 seconds covers a write that waits behind one other request.
- The message at the bottom closes when an action starts or a choice is
  applied, so it does not keep the old pause.

A write through `gh` uses the owner's own GitHub account, with no GitHub App.
So it counts as the owner's (section 4, The control issue). Measured
2026-11-29 in `factory-sandbox` (control issue 27): Start-SfApp added and
then removed `factory:paused` from a browser. Both issue events had the
owner's login and `performed_via_github_app` null, and the merge proof's
rule read the pause as on, then off.

**Why the tokens, and the Host and Origin checks.** Any web page in the
owner's browser can send a request to 127.0.0.1. The tokens, the Host check
and the Origin check stop a page from another site from reading or writing
through the server. A program of another account, or with low rights, can
listen on another port of 127.0.0.1; no token goes to it, because no token is
in a cookie. A program that runs as the owner on the PC can already use `gh`
as the owner, so the server does not defend against such a program.

### The demo mode (SF-APP-DEMO-1)

A person can see the app before the factory is in a target repository. The
demo mode shows the page with example data. It reads nothing from GitHub and
writes nothing to GitHub.

There are two ways to open it:

- `Start-SfApp -Demo [-Port <n>] [-Minutes 60] [-NoBrowser]`. It needs
  PowerShell 7 and the module. It needs no `gh`, no repository and no
  sign-in.
- Open `src/app/demo.html` as a local file in a browser. It needs only a
  browser and a copy of `src/app`.

The demo is the page `index.html` with `?demo` in its address. `demo.html`
only sends the browser to `index.html?demo`, because a double click cannot
add `?demo` to an address. So the demo shows the same page and the same code
as the real app, and no second copy of the screens can drift from it.

- The example data is `src/app/demo/demo-snapshot.json`, an app snapshot
  (schema `app-snapshot`). It names only contoso and example repositories,
  no person, and no product of a target.
- A page that a browser opens as a local file cannot read a JSON file beside
  it. So `src/app/demo/demo-snapshot.js` holds the same data as a script.
  `tools/Update-SfAppDemo.ps1` writes it from the JSON file, and a test fails
  when the two differ.
- Every screen shows the notice "Demo: example data. Nothing here reads or
  writes GitHub." The foot of the list shows the date of the example data.
- The Pause part covers the page, so it shows the notice too. No text in the
  demo says that the app read GitHub or writes to it.
- The links of the example data go nowhere on GitHub. In the demo the page
  shows their words, with "example link, not on GitHub", and no link. On GitHub,
  in the details of a job, one sentence says it for the whole list.
- The page reads the example data from the script file, in the data
  interface (CLAUDE.md hard rule 2). In the demo mode it reads no snapshot
  from a server or a file, and it sends no owner action.
- The pause in the demo changes only the page in the browser. It sends
  nothing to `api/action`. A reload starts the demo again, with the pause
  off.
- The demo has one repository, so there is no repository picker.

`Start-SfApp -Demo` keeps every rule of the local server above: 127.0.0.1
only, the launch token and the session token, the Host and Origin checks,
the fixed list of files, the time limits and the same
Content-Security-Policy. These things are different:

- It opens `http://127.0.0.1:<port>/?demo#launch=<launch token>`.
- Its fixed list of files adds `demo/demo-snapshot.js`.
- `GET /api/snapshot` and `POST /api/action` get HTTP 403, and the server
  calls no boundary function. So a page without `?demo` cannot show the
  example data without the notice.

## 12. Still the owner's to decide

| Decision | Recommendation |
|---|---|
| Who presses merge | the factory, after the guard; or the owner for the first batch |
| Who makes the merge call (section 5) | the owner's merge command (SF-MERGE-COMMAND-1) until the owner chooses the Azure Functions app, or the GitHub Actions workflow after its probe 4 passes (section 14.5); the cloud scheduled task way was measured not to work (2026-11-29) |
| The coordinator host for each target (section 14.5): a cloud scheduled task, a GitHub Actions workflow or the Azure Functions app | Decided 2026-12-16 by the owner for the first end-to-end run (SF-COORDINATOR-HOST-CHOICE-1): the GitHub Actions workflow, in `factory-sandbox-public`. Why: it is the cheapest host to prove, it needs no Azure, it runs inside GitHub, and the architecture review of 2026-12-16 recommended it. What changed: the recommendation before was a cloud scheduled task first for an owner with Claude. The cloud scheduled task and the Azure Functions app stay hosts for later; the Azure Functions app only if the owner wants merges with no person and the GitHub Actions workflow cannot make them safely (a private repository on GitHub Free, section 14.5). Not decided: how a private target pays for its GitHub Actions minutes (SF-ACTIONS-SPEND-1). The merge call of the first run is the owner's merge command, as the row above says. |
| The identity of the reviewer and the security reviewer (section 5, One identity for each role) | a reviewer GitHub App of the owner for an owner with Claude; Copilot code review for an owner with only Copilot, after the review bake-off |
| First batch size | 10 items |
| Layer-2 scans for factory jobs that change a role, a permission, sign-in or the install | keep a scan on each such branch |
| A licence, and whether the factory's repository goes public (section 14.6) | Decided 2026-12-10 by the owner (SF-OWNER-DECISIONS-1, SF-SHARING-FILES-1): the MIT licence. The repository is already public (read 2026-12-10). |
| Whether a change to the agent guide or to a prompt gets a security pass (section 16; SF-AGENT-GUIDE-RISKY-PATH-1) | Decided 2026-12-10 by the owner (SF-OWNER-DECISIONS-1): yes. The agent guide and the prompts go on the list of risky paths in AGENTS.md section 5. |
| Whether a change to the rule files of the factory's own repository gets the review and the security pass (SF-OWN-RULES-RISKY-PATH-1) | Decided 2026-12-24 by the owner: yes. `CLAUDE.md`, `AGENTS.md` and `.claude/` go on the list of risky paths in AGENTS.md section 5. How the list applies it to a small edit and to a work item file is the text of AGENTS.md, not a part of the owner's answer. |
| Who approves a change to a trust path of the factory (SF-TRUST-PATH-APPROVAL-1) | Decided 2026-12-10 by the owner (SF-OWNER-DECISIONS-1): no person. The owner cannot read code, and no money pays a person who can. Four checks take the place of the approval: attack tests that the guard must refuse (SF-GUARD-ATTACK-TESTS-1), a lock on those tests (SF-GUARD-ATTACK-TESTS-LOCK-1), targets that run releases only (SF-FACTORY-PIN-1), and SHIP from reviewers of two model families (SF-TRUST-CROSS-FAMILY-REVIEW-1). These checks are weaker than a person who reads code. The owner's words: "yes this is good". |
| A paid read of the trust code by a person (SF-HUMAN-SECURITY-READ-1) | Decided 2026-12-10 by the owner (SF-OWNER-DECISIONS-1): no. A GitHub Copilot model of another family reads all the trust code once (SF-TRUST-CROSS-FAMILY-READ-1). The owner's words: "I have no funding to pay anyone". |
| Code signing of the factory's releases (SF-SIGNING-1) | not decided. Put off by the owner on 2026-12-10 until a job goes through the sandbox (SF-FLOWS-1). Azure Artifact Signing was measured to accept the owner's credit subscription; the account was then deleted. |
| A PowerShell Gallery account and its API key (section 14.6) | the owner makes them and publishes from his own PC, with the key in his own keeping, never in a repository secret; the build session never holds it |
| A Windows CI job for the factory (SF-CI-WINDOWS-1) | Decided 2026-12-10 by the owner (SF-OWNER-DECISIONS-1): one `windows-latest` job that `CI result` needs. The job is a matrix of shares of the test files, as the Linux job is (7 on each system since SF-CI-FAST-TIMES-1). It costs no money: GitHub-hosted runners are free in a public repository (https://docs.github.com/en/billing/concepts/product-billing/github-actions, read 2026-12-10). |
| What starts the PC workers (section 7, How a worker starts; SF-PC-WORKERS-DECISION-1) | Decided 2026-11-30. The owner's part: a work type on the PC is a valid choice, the catalogue keeps its PC work types, the owner presses nothing to start a worker, and nothing uses Windows Task Scheduler. The maintainer's part, not an owner decision: one local scheduled task of Claude Code Desktop runs a command of the factory module, on Windows or macOS. |
| What starts a Claude cloud worker (section 7; SF-CLOUD-WORKER-START-DECISION-1) | Decided 2026-11-30 by the owner: the GitHub trigger on issue events. It needs no secret and uses more runs of the owner's plan. |
| What makes the call that starts the Copilot cloud agent (section 7, How the Copilot cloud agent starts; SF-COPILOT-AGENT-START-DECISION-1, SF-COPILOT-AGENT-START-NO-PC-1) | Decided 2026-12-15 by the owner: one way for every owner, inside GitHub. The coordinator adds the label `start:copilot-cloud-agent`, and a factory workflow of the target makes the call with a fine-grained personal access token. The owner makes the token for the target repository only, with the permissions of GitHub's page, and picks its expiry date. The token is the secret `FACTORY_COPILOT_START_TOKEN` of the GitHub Actions environment `factory-copilot-start`, which allows only the default branch, never a repository secret (the security pass of review round 1, 2026-12-15); a private target on GitHub Free has no environment secrets, so there the agent cannot start with no PC. The factory warns before the token expires. The reasons: one path for each lane (the GitHub Copilot lane stays in GitHub, the Claude lane in Anthropic's cloud); one way to build and test, not two; and a token for one repository is narrower than Claude's connected GitHub access, which reaches every repository that the owner granted. The probes of 2026-12-15 showed that a Claude cloud scheduled task can make the call and a workflow's `GITHUB_TOKEN` cannot (SF-COPILOT-AGENT-START-PROBE-1); the owner rejected the Claude task because it mixes the two paths. Not proven: the token from a workflow, and whether the Copilot Business or Enterprise limit applies (SF-COPILOT-AGENT-START-TOKEN-PROBE-1). Choice A of 2026-11-30, the command on the PC with `gh` as the owner, stays only as an opt-in for an owner who turns PC builders on. |
| Where builders run (section 7, Where builders run by default; SF-BUILDER-HOST-1) | Decided 2026-12-14 by the owner. A builder never runs on the owner's PC by default. Its host is a choice for each target, of three: a GitHub-hosted runner, a builder-only runner pool of the owner (private targets only), or Anthropic's cloud. The default Claude builder of every target, public or private, is the Claude cloud builder in Anthropic's cloud, on the owner's Claude plan (one way, nothing special unless it is needed). A builder never runs on a runner that runs the target's CI. A private target never depends on included GitHub Actions minutes. On a public target the Copilot cloud agent runs on a GitHub-hosted runner. On a private target it runs on the owner's builder-only pool of ephemeral single-use self-hosted runners (Ubuntu x64), never the CI runners. A small starter makes one fresh machine for each job, and its credential stays in Azure Key Vault. The Claude builder uses that pool only when the owner chooses it. The Copilot cloud agent's custom environment was considered and rejected: its machine runs all the time, its host is a prerelease, and it holds a Copilot sign-in. The Claude Code GitHub Action builder, signed in with the plan key `CLAUDE_CODE_OAUTH_TOKEN`, is the second choice of Claude builder. An owner with only GitHub Copilot gets the Copilot cloud agent. The goal is that no worker of any role runs on the PC by default and the PC runs only the app; since 2026-12-16 a new install sets no PC work type on (section 7, The starter set; SF-WORKTYPE-STARTER-SET-1). A PC work type is a work type that the owner turns on, after a warning that it runs with the owner's own GitHub sign-in and rights. The switch of `gh` on the PC to a fine-grained token (decided 2026-12-11) is no longer a step for every owner: a `gh` sign-in is for the whole PC, so it changes every other project of the owner. |
| When the pull request of a job opens (section 14.5, Who opens the job's pull request; SF-CI-AFTER-REVIEW-1) | Decided 2026-12-30 by the owner: after the review, for every target, with no setting. The review and the security pass read the branch, and the CI of the pull request runs on the commit that passed. Decided 2026-12-31 by the session, and the owner can reverse it: the session of the last reviewer opens it, and the code decides if it is due. |
| Where the Claude reviews run (section 5, How a Claude cloud reviewer works; SF-CLOUD-REVIEWERS-1, SF-REVIEWERS-OFF-PC-1) | Decided 2026-12-30 by the owner, after a picture of where each part of the factory runs: the Claude reviewer and the Claude security reviewer run in Anthropic's cloud, on the owner's Claude plan. Each one is a cloud scheduled task of the target. A sandbox run proves them (SF-FIRST-RUN-SANDBOX-1). |
| The test record check in the first end-to-end run (section 5, The test record; SF-FIRST-RUN-LIST-1, ranks 18 to 20) | Decided 2026-12-30 by the owner: off for the first job, on for the second flow of SF-FLOWS-1. It changes the decision of 2026-12-03 that the first run has it. The reason: the check needs a GitHub App of its own and was never measured, so a fault in the first job is easier to find without it. |
| The effort level of Copilot code review (section 5, A reviewer that reads only a pull request; SF-MODEL-CHOICE-1) | Decided 2026-12-30 by the owner: the level is a choice of the owner, as the model is. The choices are Lite, Balanced, Max and Adaptive. The review bake-off informs the choice and never makes it, because a test of reviews is partly a matter of opinion. |
| Which builder takes a risky job or a complex job when no PC builder is on (section 7, Which builder takes a risky job or a complex job; SF-ROUTE-BUILDER-HOST-1) | Decided 2026-12-15 by the owner: choice A of SF-ROUTE-BUILDER-HOST-1. It replaces the decision of 2026-11-30 that a risky job never goes to a cloud builder (SF-JOB-FACTS-1). A probe must show that a builder of a host cannot change a rule or read a secret. After that probe, the builder of that host takes risky jobs and complex jobs. A risky job still gets the security pass, and the guard still checks it. Probe 6 of SF-ACTION-BUILDER-SANDBOX-1 showed this for Anthropic's cloud on 2026-12-15. So a risky job and a complex job can go to a builder on the PC or in Anthropic's cloud. The runner hosts wait for their probe (SF-ROUTE-RUNNER-HOST-1). |
| The source of the factory's structure and terms (section 3b; SF-LOOPS-DESIGN-1) | Decided 2026-12-03 by the owner: the engineering post that section 3b names is the factory's official source, and the factory uses its terms. The owner's words: "it should influence the design & framework fully as its official... the terminology should align". |
| Where the owner stands in the loops (section 3b, The owner's role) | Decided 2026-12-03 by the owner: the factory starts at the end state of the source. No person reads code at the seam. The owner says what "done" means when the decider is not sure, says yes or no to proposed rules, and answers judgement questions. The owner's words: "i want to start at the end state... I'm not a dev and cannot read code anyway so me looking at something means nothing. I want to be the judgement/decision in plain terms not review code." |
| What the outer loop reads (section 3b, The outer loop) | Decided 2026-12-03 by the owner: the feedback sources are a list in the settings file of each target, and an issue from any account is one of them. The owner's words: "make sure that outer loop is flexible... an outer feedback ... would also include issues that someone in the community files in github issues". |
| Who orders and routes the job queue (sections 4b, 6 and 7; SF-QUEUE-AGENT-1) | The owner's direction of 2026-12-03: an agent manages the job queue. The decider proposes each job's priority, answers how difficult each job is, and answers a tie between the Claude path and the GitHub Copilot path. The owner's words: "the way you drew the decider is ONLY for feedback. isn't the job queue also managed by an agent as to what items in the queue are priority, easy vs hard (and eventually split that work into different paths via claude or GHCP (if you do both tools)?" The rules of the path choice and the rule that no priority is a default are recommendations until the owner confirms them. |
| Who says yes to a backlog item that feedback made (section 3b; SF-OUTER-LOOP-1) | not decided; scope is the owner's, so the recommendation is that such an item waits for the owner's yes |
| Whether a "no effect" change in a report of outside changes needs the owner's yes (section 3b, A report of outside changes; SF-OUTER-LOOP-1) | Decided 2026-12-05 by the owner: no. The change becomes a job that changes only the pin, and the guard checks it as every job. The owner answered "Yes, no ask needed" to the question whether such an update can merge without a yes while the guard still checks it. |
| Whether a target uses Code Review of Claude Ship as its cloud reviewer (section 3a, New Claude features and the roles; SF-CLAUDE-CODE-REVIEW-PROBE-1) | not decided; it needs a Team or Enterprise plan and usage credits. The recommendation: keep it off, and run the sandbox probe first, with a spend limit for the month that the owner sets |
| Whether the factory pays for ultrareview as a reviewer (section 3a; SF-ULTRAREVIEW-PROBE-1) | not decided; each review costs usage credits after three free runs. The recommendation: keep it off, and run one sandbox probe with the free runs |
| Whether a target that the factory works has a Claude Approvals policy file (section 3a, Claude Approvals and the guard) | not decided. The recommendation: no policy file in version 1. If the owner wants one, every rule says `claude: comments`, and GitHub auto-merge and the merge queue stay off |
| Whether PR Steward is on in a target that the factory works (section 3a) | not decided. The recommendation: off, because it is a worker that the coordinator does not start |
| Who starts a release of the factory (section 15, What a release holds) | the owner, as for a target (section 9, step 6) |
| A Major release of the factory, and version 1.0.0 (section 15, The version number) | always the owner's (section 8) |
| Whether a Patch update of a target starts with no question (section 15, How a target learns of a newer release) | no: the factory asks for each update, until the owner changes this in the settings file |
| Whether the factory repository locks each release with GitHub's immutable releases (section 15, What a release holds) | yes, if its GitHub plan has the setting; not verified |
| Whether the factory becomes a target of itself (section 15; SF-FACTORY-OWN-TARGET-1) | the owner's choice at cut-over (section 10) |
| The order of the real targets (section 10, stage 5; SF-FIRST-TARGET-ORDER-1) | Decided 2026-12-14 by the owner. The first real target is small: a new repository, or a small existing project of the owner. A large and complex project of the owner comes only after the factory works the small target well. The reason: when a job fails in a complex project with CI that is not reliable, nobody can tell whether the factory or the project caused it. The first test starts from a design, not from a backlog written by hand: the owner gives the factory a design for a new repository, and the factory builds it. Not decided: whether that new repository is public or private, and the owner makes it. The recommendation: public, because GitHub-hosted runners are free in a public repository (https://docs.github.com/en/billing/concepts/product-billing/github-actions, read 2026-12-10). |
| Any decision of section 14 | each one stands until the owner reverses it |

## 13. The bootstrap: putting the factory into a repository

The factory goes into any repository on GitHub, new or existing, with one
command from the factory repository:
`tools/Install-SfFactory.ps1 -Repository <owner>/<name>`. It is safe to run
again: it reads what is there, adds only what is missing, and never deletes or
rewrites the target's own files.

Decided 2026-11-29 from SF-ARCH-REVIEW-1 (the owner can reverse it; section
14.6): the one install method is the factory's PowerShell Gallery module.
The bootstrap becomes a command of that module. The bootstrap's own branch
writes how the command changes.

The steps:

1. **Read.** The bootstrap reads the target: its default branch, its CI
   workflows, a backlog if one exists (a folder of files or a set of issues),
   and the factory files if a run already put them there. A new project has
   none of these. A repository with no commit stops the bootstrap: a pull
   request needs a commit on the default branch, so the owner makes a first
   commit and runs it again. The bootstrap reads the head commit of the
   default branch once, and reads the file list and every file at that
   commit. A missing or malformed commit id is Not known, and the bootstrap
   stops. An answer with no file list, or with no text for a file, is Not
   known too. It is never an empty target or an empty file
   (SF-BOOTSTRAP-BASE-RACE-1).
2. **Tools.** The bootstrap reads the tools on the PC it runs on: `gh`
   (required), Claude Code and GitHub Copilot CLI. It asks GitHub whether the
   target has the Copilot cloud agent, and whether a Claude cloud scheduled task can reach
   the target. It reads the Copilot cloud agent from the target's assignees
   list; that this read is right is to prove (SF-BOOTSTRAP-1). Whether a
   cloud scheduled task can reach the target is not read yet (SF-BOOTSTRAP-ROUTINE-1).
3. **Roles.** Each work type whose product is missing is off in the target's
   registry. The PC that runs the bootstrap is not always the builder PC, so
   the owner confirms the PC work types in Your actions. The decision of
   2026-12-14 (section 7, Where builders run by default): each PC work type
   is off by default, and the owner turns one on after a warning that it
   runs with the owner's own GitHub sign-in and rights. Since 2026-12-16 the
   catalogue sets only the starter set on, and no PC work type is in it
   (section 7, The starter set; SF-WORKTYPE-STARTER-SET-1). The warning is
   not built (SF-BOOTSTRAP-PLAN-KEY-1). Every role must have at least one
   choice that is on: the coordinator, a builder, a reviewer and the
   release security scan (section 3a). If a role has none, the bootstrap
   stops and names that role and the tools that can fill it.
   A "to prove" choice does not count as on until its probe passed. The owner
   can set one on knowingly; the bootstrap then says that it is unproven.
   A missing decider, security reviewer or layer-2 scan does not stop the
   bootstrap: each job that needs one waits for the owner (section 3a). The
   decider was a required role until 2026-12-16 (SF-WORKTYPE-STARTER-SET-1).
   It stays not required now that the decider workflow is built. The
   coordinator counts no answer from any other place, and the workflow needs
   a GitHub App that only the owner can make, after the install. The report
   says why no decider works: it is not built, it is off, or it is on and the
   owner did not accept it (SF-DECIDER-WORKFLOW-1). The owner
   accepts a "to prove" choice with a parameter of the command
   (`-AcceptUnproven <key>`), never at a keyboard prompt. A choice whose
   product is missing stays off, even when the owner accepts it.
   At most one coordinator is on in a registry the bootstrap writes
   (SF-ACTIONS-BOOTSTRAP-1): two hosts with two locks could act on one job,
   and a run of either host does nothing while the other is on (section
   14.5). The coordinator the owner names with `-AcceptUnproven` wins; else
   the first in the catalogue's order. The catalogue sets only the GitHub
   Actions coordinator on (section 7, The starter set). The bootstrap sets
   the others off and says so. If the owner names two coordinators, the
   bootstrap stops.
4. **Labels.** The bootstrap makes each factory label (section 4) that is
   missing, through the GitHub REST interface. It never deletes or renames a
   label.
5. **Files.** The bootstrap opens ONE pull request in the target, never a push
   to `main`. The pull request holds:
   - `.factory/settings.json` (schema `target-settings`), from what step 1 read
     and the defaults;
   - `.factory/work-types.json` (schema `work-types`), from steps 2 and 3;
   - `docs/backlog/README.md` with the item format, when the target has no
     `docs/backlog` folder (no backlog, or a backlog of issues);
   - the builder and reviewer agent definitions for the work types that are
     on;
   - the start, status and stop scripts of each work type that is on and
     gets a start record, from the templates that the catalogue names, at
     the paths that the catalogue names (section 7, Where the scripts come
     from; SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1). The scripts of the Copilot
     cloud agent go only with the Copilot start workflow (below). A script
     that the target has is never changed. Your actions names each work
     type that is on and has no script in the target or in the pull
     request;
   - a final CI job named `CI result` that needs every other job (section 5,
     and the factory's AGENTS.md section 3), added to the target's CI, or a
     small CI workflow when the target has none. When more than one workflow
     runs on pull requests, or a workflow cannot be read, the bootstrap
     changes no workflow and says so in Your actions. The bootstrap stops,
     as Not known, where an added `CI result` job would fail on every pull
     request or not run on some: a job with its own `if:` condition, a
     `pull_request` trigger with a branch, path or type filter, or a working
     directory in the workflow's top-level defaults. It names each one, and
     the owner changes the workflow. The bootstrap names the job by hand as a
     way out only where the guard then accepts that job, and it names the
     section of the agent guide that shows the job. A job added later is the
     guard's to check (SF-CI-RESULT-NEEDS-1). If a job of that
     CI has `continue-on-error`, the bootstrap still adds the job, and Your
     actions names each such job, because the guard refuses each merge until
     the owner removes it (SF-CI-CONTINUE-ON-ERROR-1). It does the same for
     each file that this CI calls, and for each call that the guard cannot
     follow (SF-CI-CALLED-FILES-1). It does the same for
     `env` and other keys at the top of that workflow that the guard refuses
     (SF-CI-RESULT-STEP-1).
   - when the GitHub Actions coordinator is on in the registry, new or the
     target's own: its workflow `.github/workflows/factory-coordinator.yml`
     and the module copy in `.factory/module/` (section 14.5, The bootstrap
     writes the GitHub Actions coordinator).
   - when the Copilot cloud agent is on in the registry, and the
     environment `factory-copilot-start` is ready: the workflow
     `.github/workflows/factory-copilot-start.yml`, the three scripts of
     the work type and the module copy (section 7, How the Copilot cloud
     agent starts, What the bootstrap writes;
     SF-COPILOT-AGENT-START-BOOTSTRAP-1). The bootstrap reads the
     environment only when the agent is on. A missing or not-known
     environment writes none of them.

   The pull request comes from one new branch, `factory/bootstrap`, with one
   commit. While that pull request is open, the bootstrap opens no second
   one. The branch can stay after its pull request merges
   (SF-BOOTSTRAP-BRANCH-REUSE-1). So the names are a fixed list:
   `factory/bootstrap`, then `factory/bootstrap-2` to `factory/bootstrap-9`.
   The bootstrap reads every name on the list, and the open pull requests of
   each branch that is there. When no pull request is open, it asks GitHub
   to compare the head commit of each branch with the commit that step 1
   read. The answers are:

   | The default branch has the head commit of the branch | What the bootstrap does |
   |---|---|
   | yes, for every branch | It takes the first free name on the list. When no name is free, it asks the owner to delete the merged branches |
   | no, for one branch | It writes no file and no pull request. Your actions names the branch and its commit, and says when to delete it |
   | Not known, for one branch | It writes no file and no pull request. Your actions says Not known, with what GitHub answered |

   - The answer is yes only when the status is `ahead` or `identical` and the
     merge base is the head commit of the branch. It is no only when the
     status is `behind` or `diverged` and the merge base is another commit.
     Each other answer, and a failed read, is Not known. The four status
     words and the merge base are in GitHub's OpenAPI description, "Compare
     two commits" (github/rest-api-description at commit 969698b, read
     2026-12-24).
   - A squash merge or a rebase merge makes new commits, so the default
     branch does not have the commit of the branch. The bootstrap cannot see
     that merge in the history. The answer is no, and the owner deletes the
     branch.
   - The bootstrap compares with the commit that it read, not with the
     branch name. A merge that comes after that read is not in the files of
     the plan, so it does not count.
   - Two runs at one time take the same name. The call that makes a branch
     is a POST to `git/refs`, which moves no branch. The second run gets a
     refused write, and opens no pull request. This holds only while no
     bootstrap branch is deleted between the reads of the two runs. After
     such a deletion, the two runs can take two names and open two pull
     requests. The next run finds both and stops.
   - An open pull request counts only when its branch is in the target. The
     bootstrap reads the full name of the head repository. When GitHub does
     not give it, the bootstrap stops as Not known.
   - When GitHub gives the target another name than the owner typed, the
     bootstrap stops and gives the new name. Letter case does not matter. An
     old name would go into the files that the bootstrap writes.
   - The line that lets the owner delete a merged branch names the commit
     that was read. The owner deletes the branch only while GitHub shows
     that commit as its head.
   - The bootstrap never moves or deletes a branch, so it loses no commit.
   - When more than one bootstrap pull request is open, the bootstrap stops
     and names each one.

   The branch names and the history answers have no sandbox run yet
   (SF-BOOTSTRAP-REUSE-SANDBOX-1).

   The bootstrap builds its commit on the
   commit that step 1 read, and does not read the head again. So a push to
   the default branch during the run is not in the plan, and it is not in the
   bootstrap's commit. Two cases follow:
   - The push and the plan change the same lines. Not verified: that GitHub
     then shows a conflict on the pull request and refuses the merge
     (SF-BOOTSTRAP-PIN-SANDBOX-1).
   - A force push takes commits out of the default branch during the run. The
     bootstrap's commit still has them as ancestors. A merge commit of the
     pull request then brings the removed commits back into the default
     branch.

   In both cases, the owner closes the pull request, deletes its branch
   and runs the bootstrap again. The run that opened the
   pull request does not see either case. A second run stops in the second
   case, because the commit does not start from a commit of the default
   branch. No run gives these three steps yet (SF-BOOTSTRAP-CONFLICT-1).

   When its pull request is open from an earlier run, the bootstrap vouches
   for it only when it is unchanged. The author, the branch it merges into
   (the default branch), the one commit, its parent and its files must be what
   the plan makes. The parent, the file lists and
   the texts are read by the id of the head commit, never by the number of the
   pull request. If the commit list does not give that id, the commit is Not
   known, and the bootstrap vouches for nothing (SF-BOOTSTRAP-VOUCH-2).
6. **Your actions.** The bootstrap lists what only the owner can do for this
   target:
   - Make or install the factory's GitHub App on the target (section 5, The
     merge identity; docs/owner-actions.md, action 14). The
     bootstrap prints the exact steps and the permissions section 5 needs:
     write access to contents and pull requests. Whether setting labels on
     issues also needs write access to issues is to prove: the App probe
     (section 10, stage 1) measures it. Merging waits until the App is
     installed.
     This step waits for SF-WORKER-ADMIN-TOKEN-1 (section 5, The worker's
     token on the PC). While a PC worker uses an account with admin rights,
     it can change the ruleset or read the App's key. So the step says
     first: do not start it until the readiness line Worker admin rights
     (below) is Passed. Since 2026-12-14 that wait applies while a PC
     work type of any role is on. When no PC work type of any role is on,
     the step waits for the proof of each builder of the target:
     - a Claude builder on a runner or in Anthropic's cloud: the probe
       that it cannot change a rule or read a secret
       (SF-ACTION-BUILDER-SANDBOX-1);
     - the Copilot cloud agent: the same proof for the agent, whose pull
       request and commits carry the owner's GitHub user
       (SF-COPILOT-RUNNER-PROBE-1, SF-COPILOT-AGENT-1).
     The words that the bootstrap prints do not say this yet
     (SF-WORKER-ADMIN-PC-ONLY-1).
   - When the Claude Code GitHub Action builder is on: run
     `claude setup-token` once, and keep the result as the repository
     secret `CLAUDE_CODE_OAUTH_TOKEN` of the target. The owner does this in
     the browser. The bootstrap and every session of Claude never read,
     print or type the value. Claude's page says that the token works on
     the Pro, Max, Ultra, Team and Enterprise plans
     (https://code.claude.com/docs/en/github-actions, read 2026-12-14). The
     bootstrap does not print this step yet (SF-BOOTSTRAP-PLAN-KEY-1).
   - When a Claude choice is on: install the Claude GitHub App, and approve
     the cloud scheduled task's connection to GitHub. The Claude Code documentation
     (https://code.claude.com/docs/en/github-actions, read 2026-11-28)
     installs the App with `/install-github-app` in Claude Code, or at
     https://github.com/apps/claude. That these steps are enough for a
     cloud scheduled task is to prove (SF-BOOTSTRAP-1).
   - Confirm the PC work types (step 3).
   - When a PC work type is on: make one local scheduled task in the Claude
     app, with the exact prompt that the bootstrap gives (section 7, The
     owner's PC). The owner does this once. The line gives the steps of the
     Desktop scheduled tasks page, then the prompt (SF-WORKER-START-PC-1).
   - Read the line about the scripts of the work types. It names each work
     type that is on and has a missing script. When the factory has no
     template of a script, the line says so (SF-WORKTYPE-STARTER-SET-1). A
     work type with no start script starts no worker.
   - When the Copilot cloud agent is on and its environment is not ready:
     the words of the readiness line Copilot start, and the steps for the
     token (docs/owner-actions.md, action 17). The owner makes a
     fine-grained personal access token for the target only, with the
     permissions of section 7 and an expiry date. The owner keeps it as the
     secret `FACTORY_COPILOT_START_TOKEN` of the environment
     `factory-copilot-start`, never as a repository secret. The step waits,
     as action 14 does, for the line Worker admin rights. The factory never
     asks for the token (SF-COPILOT-AGENT-START-BOOTSTRAP-1).
   - Name the version in work (section 8) in the settings file. A new
     settings file names the account `gh` runs as as the one owner, and
     gives null for the version in work. The bootstrap makes the control
     issue itself (below, The install for a new owner).
   - Read the line about the branch protection of the default branch (below).
   - Read the line about the decider (SF-DECIDER-SOURCE-1; section 5, The
     decider's identity). The bootstrap writes no decider source. So the
     line says that no comment counts as an answer of the decider, and that
     each new job waits for the owner, also with all its job facts on
     labels. When the
     settings file has a decider source on an account that another role
     uses, the line names the login and says that the coordinator counts no
     answer from it. Both lines point to docs/owner-actions.md, action 16.
   - On a public target: limit comments to collaborators, and set the limit
     again before it ends (The comment limit, below; SF-STRANGER-RUNS-1).
   - Approve the import of an existing backlog, if one is listed (below).
   - Merge the bootstrap pull request. Nothing starts until it is merged.
     The line names the full id of the commit that the bootstrap checked, or
     that this run made. It says to merge only when GitHub shows that commit
     as the head. A run with `-PlanOnly` made no commit, so its line names
     none (SF-BOOTSTRAP-VOUCH-2).

   Every line of the report, and the text of the pull request, goes through
   one filter. A line break in a name becomes a space, and other control and
   format characters go out. So a name from GitHub, such as a path, cannot
   change the terminal or add a line (SF-BOOTSTRAP-VOUCH-2).

**An existing backlog in another format.** The bootstrap lists its entries:
the issues or the files it found in step 1. The owner approves the import in
Your actions. Then one import pull request writes one item file for each
entry, in the factory's format, with a link back to the source. From then on,
the item file is the spec. Intake then sorts each item: each becomes a job
ticket at `factory:to-sort`, and the decider sorts it. When the existing
backlog is GitHub issues, intake uses each original issue as the job ticket
and makes no second issue.

**An existing CI** keeps its jobs. The bootstrap adds only the `CI result` job
that needs them all. If the target's CI already has a job by that name, the
bootstrap reads it and says whether it needs every other job, which jobs
have `continue-on-error`, what is wrong in the files that the CI calls, and
what differs from the factory's own job. The guard refuses each merge until the owner puts in the factory's job (section 5,
Merging). The readiness check says Not known when the factory cannot read that.

**Removal** is the reverse pull request, and the removal of the factory
labels. The owner approves both. The target's own files stay as they are.

**What it never does:** push to `main`, store a secret, hold a private key,
or start a worker. The coordinator starts work only after the bootstrap pull
request is merged.

**A newer factory release:** section 15 says how it reaches a target.

**An AI agent that does the install for the owner:** section 16 says what
it reads, what it runs and what it asks.

### The install for a new owner (SF-INSTALL-NOVICE-1)

The install method is one PowerShell Gallery module (section 14.6). Its
manifest names every exported cmdlet and has the fields the Gallery shows.
The owner publishes it with his own key; no build session publishes it
(SF-GALLERY-PUBLISH-1).

- **The tools, not the keys.** `Invoke-SfBootstrap -Tools claude|copilot|both`
  (and the same parameter of `tools/Install-SfFactory.ps1`) says which tools
  the owner has. Only the work types of those tools can be on. Each catalogue
  entry names what it needs (`needs`) and its agent definition (`agentFile`),
  so a new entry needs no code. The bootstrap accepts each to-prove choice
  of the starter set that a sandbox probe measured (`measuredBy`), and the
  report names each one as not proven (section 7, The starter set;
  SF-WORKTYPE-STARTER-SET-1). It accepts no choice outside the starter set.
  With `-Tools claude`, the owner also accepts the Claude cloud reviewer and
  the Claude cloud security reviewer with `-AcceptUnproven`: no probe
  measured them. With `-Tools copilot`, the GitHub Actions coordinator fills
  the coordinator (SF-ACTIONS-BOOTSTRAP-1; probes 1, 2, 3 and 5 of
  SF-ACTIONS-HOST-1 measured it). A Copilot-only owner still stops on the
  builder, the reviewer and the release security scan: the starter set has
  no Copilot choice for them, so he accepts each one with `-AcceptUnproven`
  (SF-TOOLS-COPILOT-2, SF-WORKTYPE-STARTER-SET-COPILOT-1).
- **Not built.** The proof value `not-built` (work-types v2) marks a choice
  with no code. No owner can accept it, not even with `-AcceptUnproven`: the
  plan stops and names the role. Routing and the role check never use it.
- **The control issue.** The bootstrap looks for an open issue with the title
  `Factory control` that the account `gh` runs as, or an owner, made. An issue
  that another account made never counts. When the settings file in the pull
  request names no control issue, the pull request step makes that issue
  first and writes its number into the file. A second run finds the issue
  and makes no other. The control issue and the lock issue are never backlog
  entries to import. A version 2 settings file of the target is the owner's:
  the bootstrap never changes it, and names the issue it found in Your
  actions.
- **Settings version 1.** Every reader refuses a version 1 settings file, so
  the pull request moves it to version 4, with one move for each version
  step, in order (section 15). The move to version 2 adds the account `gh`
  runs as as the one owner, the control issue and a null version in work,
  and keeps every other field. The move to version 3 changes the version
  only: it writes no `testRecord` section, so the test record check stays
  off (section 5, The test record). The move to version 4 changes the
  version only too: it writes no `gamingCheck`, so the gaming check stays
  off (section 5, The gaming answer). A new settings file is version 4,
  with no `gamingCheck`.
- **The reading rule** (SF-REVIEW-READS-ALL-1). The builder, the reviewer and
  the security reviewer agent read each changed file from its start to its
  end, and the code that uses what the change writes. They find the line of
  code that proves each new sentence, label and claim. The two reviewer agents
  show the tables of the report (section 5, What a reviewer read). The agents
  of this repository have the same rule, and a test holds them together.
- **The gaming question.** The reviewer agent and the security reviewer
  agent ask if the fix solves the problem that the job ticket states, or
  only makes the checks pass. Each lists the known shapes, and checks them
  against the sentences of what "done" means. The reviewer writes the
  gaming answer line (section 5, The gaming answer).
- **The record.** The reviewer agents tell each reviewer to post its report
  as one comment, the record. The first line has the verdict words of its
  kind, and the last line is the record line of its start record (section
  5, Who writes each record).
- **Trusted sources.** With `-Tools claude` or `both`, a new or moved settings
  file gets four trusted sources: the account `gh` runs as through the Claude
  GitHub App for the coordinator, the reviewer and the security reviewer, and
  the same account with no GitHub App for the layer-2 scan record. These are
  the sources `factory-sandbox` works with. No Copilot source is measured.
  When the GitHub Actions coordinator is on, the coordinator's source is
  `github-actions[bot]` through the GitHub App `github-actions` instead, for
  every `-Tools` choice (section 14.5). The bootstrap writes no decider
  source: no account that it knows is the decider's own (section 6;
  SF-DECIDER-SOURCE-1).
- **The reviewer's identity** (SF-VERDICT-SOURCE-1). The owner's login is a
  builder's login too (section 5, One identity for each role). The file has
  `factoryMergesByItself` false, so the reviewer sources work while the
  owner presses merge. When a reviewer or security reviewer source uses an
  account that builders or the coordinator use, Your actions says so. It asks
  for one GitHub App for both kinds before the factory merges by itself
  (docs/owner-actions.md, action 11). A file with no reviewer source gets a
  Your actions line for both kinds.
- **The reviewer's place** (SF-REVIEWER-SOURCE-MATCH-1). Your actions names
  each reviewer and security reviewer that is on and whose place does not
  match its trusted source, or whose place is not measured (section 5, Where
  each reviewer posts from). It says what that means and what the owner does.
- **Branch protection.** The bootstrap reads the classic branch protection
  rule of the default branch and every page of the ruleset rules that apply
  to it. It reads what the rules ask (SF-READY-PROOF-1), not only whether a
  rule is there. The factory needs three things from them, from either read:
  - a pull request before each merge: the classic
    `required_pull_request_reviews` object, or a ruleset rule of type
    `pull_request`;
  - the status check `CI result`: a context `CI result` in the classic
    `required_status_checks` (`contexts` or `checks`), or in the
    `required_status_checks` parameter of a ruleset rule of that type;
  - a block on force pushes: the classic `allow_force_pushes.enabled` false,
    or a ruleset rule of type `non_fast_forward`.
  The field and type names come from GitHub's REST pages "Get branch
  protection" and "Get rules for a branch" (read 2026-11-29). No sandbox
  answer with these rules is recorded yet (SF-READY-RULES-PROBE-1). A
  classic answer with no `allow_force_pushes` object leaves that need Not
  known.
  It writes one line in Your actions: protected (all three are there); the
  rules do not have some of them (each one named); not protected, only when
  both reads find no rule ("Any account with write access can push to it");
  or Not known. A need that one read cannot say, and the other read does not
  give, is Not known. Measured 2026-11-29: a private repository of a
  GitHub Free account answers both reads with HTTP 403 "Upgrade to GitHub Pro
  or make this repository public to enable this feature." The factory then
  works without branch protection, and the owner knows it.
- **Who may bypass the rules** (SF-READY-BYPASS-1, review finding SR-02). A
  need counts from a read only when no account can bypass that read's rule
  for that need. Only the merge GitHub App may bypass, for pull requests
  only (section 5, The merge identity). Each other bypass makes the line say
  that the rules are not complete, and the line names the bypass. The read
  of the merge identity (The readiness check, below) finds the App. Its
  bypass is not counted: the App can change main past every rule already.
  When the settings file names the merge identity, the check compares the
  two (SF-READY-MERGE-BYPASS-1). What the bootstrap reads:
  - The classic `enforce_admins.enabled` false lets admins bypass the whole
    classic rule. No boolean `enabled` is Not known.
  - A user, team or GitHub App in the classic
    `required_pull_request_reviews.bypass_pull_request_allowances` can merge
    with no pull request. That bypass is of the pull request need only.
  - For the rulesets, it reads every page of `GET repos/<o>/<r>/rulesets`
    with `includes_parents=true` and `targets=branch`, only when a ruleset
    rule applies to the branch. Each actor in `bypass_actors` of an `active`
    ruleset can bypass the ruleset rules. A ruleset that is `disabled` or in
    `evaluate` mode does not count. `bypass_actors` is not a required field
    of the answer: an active ruleset with none is Not known. A failed read is
    Not known.
  - The read does not check which branches each ruleset targets, so a
    ruleset for another branch counts too (SF-READY-BYPASS-SCOPE-1).
  - The status check `CI result` with no GitHub App is not Missing. The
    cases are a classic check with `app_id` null or -1, `CI result` only in
    the classic `contexts`, and a ruleset check with no `integration_id`.
    The line then says that any GitHub App can report it. The guard counts
    only the `CI result` run of GitHub Actions (section 5).

  The field names come from GitHub's REST pages "Get branch protection" and
  "Get all repository rulesets" (read 2026-11-30). The second page lists
  `bypass_actors` with no note on who sees it; the page "Get a repository
  ruleset" says it comes only to an account with write access to the ruleset.
  No sandbox answer with a bypass is recorded yet (SF-READY-RULES-PROBE-1).
- **The readiness check.** `Test-SfFactoryReady -Repository <owner>/<name>`
  reads the target and writes nothing. For the labels, the settings file, the
  registry, the control issue, the CI result job, branch protection, the
  coordinator, the scripts of the work types, the reviewer identity, the
  reviewer source, the decider identity, the merge identity, the Copilot start, the merge
  environment, the comment limit and the worker
  admin rights, it says
  Passed, Missing or
  Not known. The scripts are Missing when a work
  type that is on does not have its start, status or stop script in the
  target, and the line names each one (section 7, How a worker starts). Branch protection is Passed only when the rules have all three
  things above and no account can bypass them; it is Missing when a rule does
  not have one of them, or an account can bypass it, and the line names each
  one. The reviewer identity is Missing when the settings
  file has no reviewer or no security reviewer source, or when such a source
  uses a login that a builder, the coordinator or the decider can use (the
  logins of `Get-SfOtherRoleLogin`: each owner, `github-actions[bot]`, each
  coordinator login and each decider login; section 5, One identity for each
  role). The reviewer source (SF-REVIEWER-SOURCE-MATCH-1; section 5, Where
  each reviewer posts from) is Missing when no reviewer is on, or when the
  place of one that is on does not match its trusted source. It is Not known
  when a place is not measured, and Passed only when each one matches. The
  decider identity (SF-DECIDER-SOURCE-1; section 5, The decider's
  identity) is Missing when the settings file has no decider source, or when
  a decider source uses a login that another role can use (the reader's own
  list, `Get-SfDeciderRefusedLogin`); it is Passed otherwise. The bootstrap
  writes no decider source, so this line is Missing after an install. The coordinator is
  Missing when more than one coordinator is on, and the GitHub Actions
  coordinator is Missing without its workflow or `factory-commit.txt`. It is
  also Missing when the workflow does not name an account of the settings
  file, or when the target is not private and the workflow has no rule about
  who can start a run with a comment (section 14.5, Who can start a run).
  The merge identity (SF-MERGE-IDENTITY-BYPASS-1; section 5, The merge
  identity) reads the same two answers as branch protection:
  - Passed when a ruleset rule of type `update` applies to the default
    branch, and the one bypass actor of every active branch ruleset is one
    GitHub App in bypass mode `pull_request`. The line names the App's id,
    and asks the owner to check it. It says that no sandbox run measured the
    refusal yet.
  - Missing when no rule of type `update` applies. The line says that any
    account with write access, also a worker, can merge past the guard, and
    that the guard is a rule of the factory, not a rule of GitHub.
  - Missing when nobody can bypass that rule (then no account can merge;
    not measured), or when another actor can bypass it, or when the App can
    bypass it with no pull request (`always`, `exempt`, or no mode, whose
    default is `always`). The line names each one.
  - Missing when a rule of type `update` has `update_allows_fetch_and_merge`
    true ("Branch can pull changes from its upstream repository", GitHub
    REST, Repository rules, read 2026-12-05). What that lets through is not
    verified, so the line never says Passed for it.
  - Not known when a read failed, or a rule, a ruleset or a bypass actor
    cannot be read, or a rule of type `update` has no boolean
    `update_allows_fetch_and_merge` (the page marks it required). Never
    Passed.
  The read does not tie the rule of type `update` to its ruleset: the
  bypass actors of every active branch ruleset count
  (SF-READY-BYPASS-SCOPE-1). That can say Missing where only the App can
  change main. It never says Passed where another account can.
  Each Missing line that names the merge GitHub App (no rule, nobody can
  bypass, another actor can bypass) sends the owner to
  docs/owner-actions.md, action 14, and says: start it only when the line
  Worker admin rights is Passed. The branch protection line that names a
  bypass says the same. When the line Worker admin rights is not Passed, the Passed words
  of the merge identity say that the account gh used for the check can have
  admin rights, or that the factory does not know. A worker with admin
  rights can change the ruleset or read the App's key. The merge identity stays Passed, because the rules of GitHub
  are there.
  The worker admin rights (SF-WORKER-ADMIN-TOKEN-1; section 5, The
  worker's token on the PC) read `GET repos/<o>/<r>/actions/permissions`
  with the account that `gh` uses on the PC. Since 2026-12-14 this line
  applies only while a PC work type of any role is on (design rule 2;
  section 7, Where builders run by default). The check still reads it for every target, and its
  Missing words still send every owner to action 15. That change is not
  built (SF-WORKER-ADMIN-PC-ONLY-1). The answers:
  - Passed for HTTP 403 with the message "Resource not accessible by
    personal access token": the token has no Administration permission.
    The line covers only the sign-in of the `gh` that ran the check, not a
    worker that starts with another token or account.
  - Missing for HTTP 200 with the Actions settings: the token can read
    them, so it can have admin rights. That a token with Administration,
    read only also gets 200 is not measured. The line sends the owner to
    docs/owner-actions.md, action 15.
  - What the check does not cover (SF-WORKER-ADMIN-SCOPE-1): an account
    with the write role, whose answer is not measured and stays Not known;
    and the permissions Environments, Secrets and Variables, which this
    read does not see.
  - Not known for any other answer: another 403 message, a 404, an error,
    no answer, or a 200 with no settings object. Never Passed.
  The check never reads the repository's `permissions.admin`: it says
  true for the fine-grained token too (section 5, Measured).
  The Copilot start (SF-COPILOT-AGENT-START-NO-PC-1; section 7, How the
  Copilot cloud agent starts, The environment) comes after the merge
  identity. It is Passed when the Copilot cloud agent is off, with no read.
  When it is on, the check reads the environment `factory-copilot-start`,
  its branch rules, its secret and a repository secret of the same name:
  - Passed when the environment allows only the default branch, holds the
    secret, and the repository has no secret of that name;
  - Missing with each reason, and the words of the private-repository
    limit when the target is private. It sends the owner to
    docs/owner-actions.md, action 17;
  - Not known when a read failed, or the rules fill more than one page.
  The merge environment (the security pass of SF-MERGE-WORKFLOW-1; section
  5, The merge identity) comes after the Copilot start. The environment
  `factory-merge` holds the key of the merge GitHub App, and its branch rule
  is the one thing that keeps the key from a run of a job branch that
  changes the merge workflow. The line is Passed, with no read, when the
  target has no merge workflow on its default branch. Else the check reads
  the environment, its branch rules, the secret `FACTORY_MERGE_KEY` and a
  repository secret of the same name, with the same rule as the Copilot
  start (`Get-SfEnvironmentKeyDecision`): Passed, Missing with each reason
  (it sends the owner to docs/owner-actions.md, action 14), or Not known.
- **The comment limit** (SF-STRANGER-RUNS-1). On a public target, any GitHub
  account can comment on a job ticket. GitHub can limit who comments, opens
  issues and opens pull requests in a public repository (Settings, Moderation
  options, Interaction limits;
  https://docs.github.com/en/communities/moderating-comments-and-conversations/limiting-interactions-in-your-repository,
  read 2026-12-24 by another session of this work; not opened from this
  container). The limit covers each coordinator host. GitHub's two pages do
  not say the same about "collaborators only": this page says that it limits
  users without write access, and the REST page below says users who are not
  collaborators. Which one is true for a collaborator who can only read is
  not verified.
  - **It ends.** GitHub keeps a limit for one day, three days, one week, one
    month or six months at most. Then every account can comment again. The
    owner sets it again. The REST page below says that every limit ends.
  - **The factory only reads it.** The readiness line Comment limit, after
    the merge environment, reads `GET repos/<o>/<r>/interaction-limits`
    (GitHub's REST description, npm `@octokit/openapi-types` 30.0.0, read
    2026-12-24; https://docs.github.com/en/rest/interactions/repos, read 2026-12-24 by another
    session of this work; not opened from this container). The answer has `limit` and `expires_at`, or it is empty when
    there is no limit.
  - Passed: the target is private (no read), or the limit is
    `collaborators_only` and it has not ended. The line names the day when
    it ends.
  - Missing: no limit, a limit that lets more accounts comment
    (`existing_users`, `contributors_only`), or a limit that ended.
  - Not known: a failed read, an answer the factory cannot read, or a target
    that GitHub does not call public or private.
  - Not verified: that the limit lets the GitHub Apps of the factory comment
    (the decider, the reviewer, `claude`, the Copilot cloud agent), and the
    permission that the read needs: the REST page states none
    (SF-STRANGER-RUNS-SANDBOX-1). Your actions says the first one to the
    owner.
## 14. Decisions from the architecture review

An independent architecture review read the whole factory on 2026-11-29
(SF-ARCH-REVIEW-1). The report is `docs/reviews/2026-11-29-architecture-review.md`.
The owner's direction of 2026-11-29: the build session improves the factory
from the findings the same day, and builds a missing part when the goals need
it. So the build session made the decisions below. Each one is marked
"decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it". Each
fact about GitHub, Microsoft, Apple or Claude below names its page. The
build session read each GitHub and Claude page again on 2026-11-29. The
Microsoft and Apple pages were read by the review on 2026-11-29. A fact with
no page says "not verified".

### 14.1 The boundary retries safe calls, and a failed read is a wait

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

**The list of calls.** A GET changes nothing, so it needs no list. Every other
call must be on one list in the boundary, `Get-SfGitHubWriteShape`. Decided 2026-12-24 by
SF-REST-POST-PATHS-1, from finding SR-11 of the security review:

- Each line of the list is one method and one path shape. The whole call must
  match the line, character by character: `post` is not `POST`. A path with a
  query string, a `.` or `..` part, or a last line break does not match.
- The calls on the list, each under `repos/<owner>/<repo>/`:

| Method | Path | What it does |
|---|---|---|
| POST | `issues` | makes a job ticket, or the control issue |
| POST | `issues/<n>/comments` | posts a comment |
| POST | `issues/<n>/labels` | adds labels |
| POST | `issues/<n>/assignees` | starts the Copilot cloud agent |
| POST | `labels` | makes a label of the factory |
| POST | `pulls` | opens a pull request |
| POST | `git/trees`, `git/commits`, `git/refs` | make the branch of the bootstrap |
| POST | `actions/workflows/factory-merge.yml/dispatches` | starts the merge workflow |
| POST | `actions/workflows/factory-test-record.yml/dispatches` | starts the test record workflow |
| POST | `actions/workflows/factory-decider.yml/dispatches` | starts the decider workflow |
| PATCH | `issues/comments/<id>` | edits the status comment |
| DELETE | `issues/<n>/labels/<name>` | removes a label |
| PUT | `pulls/<n>/merge` | the merge call |

- `Invoke-SfGitHubRest` and `Invoke-SfGitHubCall` both read the list. Each
  refuses any other call before `gh` runs, and the refusal names the list.
- `Invoke-SfGitHubRest` does not take PUT at all. Only the merge call sends it.
- GitHub also has a POST that merges one branch into another
  (`/repos/{owner}/{repo}/merges`). It is not on the list. GitHub's OpenAPI
  description names it "Merge a branch"
  (https://github.com/github/rest-api-description, commit 969698b, read
  2026-12-24).
- A new call adds one line to the list and one test case. A test fails when
  the code makes a call that is not on the list. It also fails when a line of
  the list has no call.

**Retry.** The boundary's GitHub REST call retries only a call that is safe
to make twice:

- It retries a GET, a label add, a label remove and a comment edit. These
  are the exact calls: GET on any path; POST
  `repos/<owner>/<repo>/issues/<n>/labels`; DELETE
  `repos/<owner>/<repo>/issues/<n>/labels/<name>`; PATCH
  `repos/<owner>/<repo>/issues/comments/<id>`. Each gives the same result
  when GitHub gets it twice.
- It retries at most 3 times, so it makes at most 4 calls.
- Before each retry, it waits the time that the `retry-after` header gives.
  If `x-ratelimit-remaining` is 0, it waits until 1 second after the time in
  `x-ratelimit-reset`. For a rate limit with neither header, it waits 60
  seconds, then 120, then 240, as GitHub's page says. For no answer or a
  5xx status, it waits 2, then 4, then 8 seconds.
- If a wait is longer than 60 seconds, it does not retry. The call fails at
  once, and a read gives Not known. A coordinator run has 420 seconds, so a
  longer wait would use the run. The next run tries again.
- Inside `Start-SfApp`, a wait that would pass the end of the request does
  not happen either (section 11). The read ends Not known in time.
- It retries when GitHub gives no answer, a 5xx status, a 429 status, or a
  403 status for a rate limit. A 403 is for a rate limit when
  `x-ratelimit-remaining` is 0, when it has a `retry-after` header, or when
  GitHub's message says "rate limit". It does not retry any other answer,
  for example 404, 409 or 422.
- A paged read (`gh api --paginate`) gives no headers. `gh api --include
  --paginate --slurp` puts the headers into the JSON (measured with gh
  2.98.0 on 2026-11-29). So a paged read knows a rate limit only from
  GitHub's message, and waits by the rule for neither header.
- It never retries a new comment (POST), a new pull request (POST), any
  other POST, or the merge call (PUT). An error after such a call can come
  after GitHub accepted it. The result is Not known, and the next run reads
  before it acts (section 5, The merge command).
- It waits at least 1 second between two writes. A write is every call that
  is not a GET, the merge call too. The time of the last write is kept in
  the process only: it spaces calls, and it is not the state of a job.
- The merge command's own `gh` calls move behind this one call.

Why: today the boundary makes one `gh` call and throws on a failure. One
failed call makes a job wait for the owner, and the wait stays after the
cause is gone. GitHub's best practices for the REST interface
(https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api,
read 2026-11-29) say: wait the time that `retry-after` gives; with
`x-ratelimit-remaining` at 0, wait until `x-ratelimit-reset`; with neither,
wait at least one minute and back off exponentially; stop after a set
number of retries; and wait at least 1 second between writes.
SF-RETRY-1 read that page and the rate limit page
(https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api)
again on 2026-11-29. The rate limit page says the same for a primary and a
secondary rate limit: a 403 or a 429 status, `x-ratelimit-reset` in UTC
epoch seconds, and a ban for an integration that goes on while it is
limited. Neither page says what to do for a 5xx status or for no answer.
The 2, 4 and 8 second waits are the factory's choice. SF-RETRY-1 built it.

**A failed read.** A read that fails after its retries gives Not known. Then:

- The job waits for the next run. It does not get the owner flag.
- If the reads of one job fail for 2 hours, in 3 runs in a row or more, the
  status comment gets the read wait mark. The reason says which read failed,
  since when, and that the job goes on by itself. Both the time and the runs
  must be true (SF-READ-WAIT-TIME-1, below).
- One run whose reads all work starts the count and the time again, takes the
  mark away, and the job goes on. The owner does nothing.
- The coordinator never sets and never removes `factory:needs-owner` because
  a read failed, at any state.
- The count lives on GitHub, never in a session (design rule 4).

**Where the count lives** (SF-READ-WAIT-1). The job's status comment holds
it, as `failedReadRuns` (schema `job-status`, from version 2): the runs in a row
with a failed read for the job, from 0 to 3. From version 4 it also holds
`failedReadSince`, the time from which the coordinator counts, and
`readWaitAt`, the read wait mark (SF-READ-WAIT-TIME-1, below).

- A failed read is a read of the job that GitHub did not answer after the
  retries: the job ticket (or its title), its comments, its branch, the open job tickets
  (the count of running builders), the pause on the control issue, the pull
  requests of the branch, the `CI result` runs of the head commit (its
  workflow runs and their jobs), and
  main's head commit with the compare (SF-STEP-INPUT-1).
- A document that the coordinator cannot read is not a failed read: two
  status comments, a status block that the reader refuses, a verdict record
  or an end record that the reader cannot read, or two open pull requests of
  the branch. Each of these makes the job wait for the owner at once, also
  in a run with a failed read: the count cannot live in a status comment
  that the coordinator does not know.
- If a run has a failed read, it adds 1 to the count. It writes the status
  comment first, and the reason names the read. Under the limit, the status
  comment is the only write: no label, and no worker.
- Past the limit, the status comment also has the read wait mark. It is the
  same one write. There is no owner flag and no label.
- If the reads of a run all work, the step writes the count 0. At a state
  that the step table does not move (To sort, Stopped, Merged), the run
  writes the count 0 on the status comment as it was. The reason was the one of
  a failed read, so it becomes the reason of this wait.
- A run with a failed read repairs no label that a stopped run left half
  done. The status comment is its only write.
- While the status comment shows a wait for the owner (`needsOwner` true), a
  failed read does not change the count, its time or the mark. Runs that did
  not look at the job do not count as good reads.
- **A run whose reads all work never leaves a count** (SF-READ-WAIT-TIME-1).
  Some steps write no status: a wait for the owner that the status comment
  shows, a title with no item ID, a question to the decider that GitHub did
  not confirm (section 6), and a guard decision on a head commit that moved
  (section 5). With no item ID in the title, a stop of the job also writes no
  status, only the label (the list is below). If a count or a mark is there
  after such a step or such a stop, the run takes it away in one more status
  write, on the status comment as it was (`Get-SfReadCountReset`). Else a later failed read would
  continue the old count, and the reason would say that each run since then
  failed. The rules of that write:
  - The item, the state, the round and what "done" means stay. This is the one
    exception to the rule that a title with no item ID drops the sentences
    (section 4). A wait for the owner that the comment shows keeps its reason and `needsOwner`. Else the
    reason was the one of a failed read, and it becomes the reason of the step.
  - Three steps end an old wait for the owner in the status comment, but only
    when the label is off: a question that GitHub did not confirm (section 6),
    a guard decision on a head commit that moved, and a title with no item ID.
    The question comes only after the owner ended that wait. The decision on a
    moved head comes after that too, or after a stale head whose label write
    failed (section 5): the label was never there, and the push makes the old
    pair of commits void. The third gives the owner a new reason. It does not
    check who took the label off (SF-OWNER-WAIT-ENDED-BY-1).
  - It is the last write of the run, after the comment and the label of the
    step. A run that stops before it leaves it to the next run that looks at
    the job. If the write fails, the run writes nothing more, and a later run
    tries again. If that write fails in each run, each of those runs also posts
    its claim and its release on the lock issue.
  - A stop whose own status write failed gets no second write in that run.
    GitHub can have accepted the write, and the old text would take the reason
    of the stop away. A later run whose reads all work takes the count away.
  - The same write takes an old stale head away (section 5, A stale head that
    stays). Beside a wait for the owner that the comment shows, the stale head
    stays.
  - With no count, no mark and no such stale head, or with no status comment
    that can be read, nothing is written, and the run posts no claim for it.
  - If the comment shows a wait for the owner and the label is off, the write
    waits for the job's next step: a new time on that wait would make the
    removal by the owner look old. If the owner removes the label between the
    read and this write, that removal does not count. The label comes back, and
    the owner removes it again.
- **The reason of a stop, at each state** (SF-READ-WAIT-TIME-1). A stop sets
  the label and writes its reason with `needsOwner` true, so the next runs keep
  that reason. The job status schema refuses a new status document in three
  cases: at Merged, because a stop has no merge record to give; at Stopped with
  no item ID in the title; and with a work type label that is no work type
  key. The stop then writes its reason on the status comment as it was. The
  item, the state and the merge record stay, and the count goes away. With no
  item ID in the title, the sentences of what "done" means go (section 4). A part of
  the job that the coordinator cannot read does the same. So a stop has no
  status to write only here:
  - The title has no item ID, and the state is To sort, Ready, Building, Review
    or CI. The reason is the one of the title.
  - The title has no item ID, the label says Merged, and the status comment
    does not show the merge. The reason is the one of the title (section 4).
  - The job ticket has no status comment, or not one that can be read, and the
    schema refuses a new one. Then there is no count.
- **At Merged and Stopped with the label off**, the first run that steps the
  job writes the count 0, and the sentence of the state as the reason. It also
  ends a wait for the owner that the status comment shows, because no later
  step writes the status. Nothing checks who took the label off, or if the
  label was ever there. Only the reason is lost: no job moves at these states
  (SF-OWNER-WAIT-ENDED-BY-1).
- A run counts a job one time, also when it claims the job again in a second
  round (section 5, the lock).
- If the write of the count fails, the run writes nothing more for the job
  and starts nothing. It does not add `factory:needs-owner`. The next run
  reads the count as it is. So a long outage never moves a job, and the count
  goes on when GitHub answers again.
- If the title of the job ticket has no item ID, the job waits for the owner at
  once, also in a run with a failed read (section 4, A title with no item ID;
  SF-STATUS-NO-ITEM-1). Such a failed read adds nothing to the count. A run
  whose reads all work takes away a count and a mark that are there, as above.
  Neither is an answer of the owner.
- A title that GitHub did not give is a failed read. The status comment holds
  the count then, with the item that it had. With no status comment, the run
  writes nothing.
- If the comments of the job ticket could not be read, the run cannot read
  the count. A new status comment would be a second one, so the run writes
  nothing for the job. SF-COORDINATOR-HEARTBEAT-1 tells the owner that the
  coordinator is quiet.
- If the labels could not be read and the job has no status comment, the run
  cannot write the count. It writes nothing for the job.
- If the job ticket has two status comments from the coordinator, the run
  writes no status comment. It adds `factory:needs-owner` only.
- A run that does not hold the lock writes nothing to the job, so a failed
  lock read cannot use this count. It has its own count: lock notes on the
  lock issue (section 5, A lock read that fails; SF-LOCK-UNKNOWN-1).

Why: a short GitHub outage must not ask the owner. A read that keeps failing
stays Not known (CLAUDE.md hard rule 13), and the owner can see it: the app
shows the job in Problems and in the job view, not in Your actions. A cause
that does not end by itself shows only there too, with the same sentence, for
example a script path that is a folder (SF-WORKTYPE-SCRIPTS-NOT-FILE-1). The
owner can reverse this (SF-READ-WAIT-TIME-1). A step whose
write fails, in a run with no failed read, still stops the run, and the job
waits for the owner (section 5). So does a step or a guard whose own read
fails: that is not a read of the job (SF-READ-WAIT-STEP-READS-1).

**The limit is a time** (SF-READ-WAIT-TIME-1, decided 2026-12-24; the owner
can reverse it). Runs alone do not measure a fault: a burst of events makes
three runs in a few minutes.

- The limit is 2 hours since `failedReadSince` and 3 runs in a row
  (`Get-SfReadWaitLimit`). The time alone is not enough: with no run between
  them, two short faults that are hours apart look like one long fault. The 2
  hours are the factory's choice. They let the hourly run look 3 times.
- Not known time: the count is more than 0 and `failedReadSince` is null, is
  not a time, or is after the time now (a clock that went back). Then the
  coordinator counts the time from now and keeps the count. The reason says
  that the time is Not known. Such a run never passes the limit; the runs
  after it can. A read wait mark that is already there stays, with the first
  time that the status comment holds: only a run whose reads all work ends the
  wait.
- A status comment of version 1, 2 or 3 has no time, so its count follows
  that rule. If it shows a wait for the owner, the wait stays until the owner
  removes the label.
- `Get-SfRunCount` holds the rule. It knows nothing about reads. The count of
  a stale head uses it too (section 5, A stale head that stays).

**The read wait has its own mark** (SF-READ-WAIT-TIME-1, decided 2026-12-25;
the owner can reverse it). A wait for the owner and a read wait are two
things. Only an owner clears `factory:needs-owner` (section 4,
SF-OWNER-LABEL-RULE-1). So a wait that must end by itself does not use that
label.

- The mark is `readWaitAt` in the status comment: the time at which the
  failed reads passed the limit. There is no label for it. One status write
  sets it, and one status write takes it away, so a run cannot stop half way.
- While the reads fail, each run finds the mark there and writes nothing new.
  When another read fails, only the reason changes.
- All reads work: the step `end-read-wait` writes the status comment with the
  count 0 and no mark, as the first write of the job. Then the run steps the
  job. The step comes after each rule that makes the job wait for the owner
  (a part that the coordinator cannot read, the label rules of section 4),
  and before each step that starts a worker, asks the decider or asks for a
  merge.
- The reason of that write is true at each state. A merged or stopped job gets
  the sentence of its state. A job with nothing to do now gets the reason why
  it waits. A failed read at Merged or Stopped names the read and the state,
  and never says that the job waits or goes on.
- Labels that do not fit (such as two round labels, two work type labels or
  two state labels) stop the job before `end-read-wait`. The status comment
  keeps its state and its round. It gets the label problem as the reason,
  `needsOwner` true, the count 0 and no mark. So the first run whose reads all
  work takes the mark away at each state that it steps. At Merged and Stopped
  these labels ask the owner nothing: the comment gets the sentence of the
  state.
- If the write of that step fails, the run writes nothing more for the job.
  The next run tries again. This is never a wait for the owner.
- The scripts of the work type are read only before a worker start (section 5,
  The scripts check before a worker start), and they can be the read that
  fails. So if the next step starts a worker, the run reads the scripts before
  it ends the read wait. If the job starts no worker now (the pause is on, or
  there is no room for a builder), nothing reads the scripts, and the wait
  ends. A read of the scripts that fails later starts a new count.
- A job that only waits gets no lock comment (section 5). So if the status
  comment holds a count of failed reads, the run reads these scripts before
  the claim too. After a claim, it reads them again on its lock.
- The hourly run steps a job with the mark, because it has no owner label.
- The mark is on the comment of a coordinator source. The part that reads it
  takes the one status comment by that rule, as every reader of the status.
- At Merged and Stopped the hourly run does not step the job, so an old mark
  can stay in the status comment until an event of the job. Nothing can start
  or merge there, and the app does not show it (SF-READ-WAIT-END-MERGED-1).

**A read wait beside a wait for the owner.** The two do not touch each other.

- A wait for any other reason uses `factory:needs-owner` as before, also when
  the status comment has the mark. That write keeps the mark while a read
  still fails.
- A label that the owner sets before, during or after a read wait stays until
  the owner removes it. The end of a read wait writes no label.
- If the status comment shows the wait for the owner, its reason stays while
  the label is on, whatever the reads do.
- If it does not show that wait yet, the read wait writes its own reason, with
  `needsOwner` false. When the reads work, the search for the reason goes on
  in the next run for the job (section 5, A wait whose reason needs the
  guard). So a run that stopped before its status write, and then failed reads
  for hours, still end with the true reason and the label on.
- On the GitHub Actions host, that next run is a run for an event of the job.
  The hourly run never steps a job with the owner's label. So the mark, the
  words of the failed read and the missing reason stay after GitHub answers
  again, until such an event comes. Nothing starts and nothing merges
  (SF-OWNER-FLAG-NO-RUN-1).
- When the owner removes the label and a read still fails, the reason of the
  read wait is there or comes back.
- Another account removes the owner's label during a read wait: with a failed
  read, nothing moves. When the reads work, the label rules come first, and
  the coordinator finds the reason again and sets the label again (section 4).
  A reason that the step table cannot work out again is lost, for example a
  step that failed (SF-READ-WAIT-OLD-REASON-1).

**Nothing merges and nothing starts on a job with the mark.** The
coordinator's own steps cannot: a failed read comes before every step, and
`end-read-wait` comes before the others. The parts outside the coordinator
read the mark themselves (`Get-SfReadWaitStop`). They answer Not known, write
nothing on GitHub, and never remove the mark:

| Part | When it reads the mark |
|---|---|
| The merge command, for the owner and in the merge job | After the guard allowed the commit, and before the merge call or the dispatch. The guard and its proof do not change. |
| The start of a worker in Anthropic's cloud, and of the Copilot cloud agent | On the first read of the job ticket, before its claim. |
| The start of a worker on the PC | On the read of each job, before the claim. The next run of the command tries again. A worker that runs already goes on. |

- A mark that cannot be read is Not known, never "no wait": two status
  comments from the coordinator, or one that the reader refuses. A job ticket
  with no status comment has no mark.
- A read wait can come only 2 hours after the first failed read. So two cases
  need a run that was in a queue for that time. A merge run that GitHub starts
  so late merges nothing, and the coordinator then reads a merge run that
  ended with no merge: the job waits for the owner (section 5, The merge
  identity). An event run of a cloud worker that comes so late starts nothing,
  and no new event comes for that start record
  (SF-CLOUD-START-RETRY-1).

**How it reaches the owner.** The status comment says: "Not known: the
coordinator could not read <the read>. The reads of this job failed in each
run since <time> UTC." Then it says that no worker starts and nothing merges.
The app shows the job in Problems (section 11). What comes next depends on
what the run knows:

- The reason says that the job goes on by itself when GitHub answers only if
  the run read the labels and who changed them, and they stop nothing.
- The label "Waits for the owner" is on, or an account that is not an owner
  removed it: the reason says that the job also waits for the owner.
- The labels or who changed them were not read, or they do not fit: the reason
  does not say what the job does next.

One read can fail also when GitHub answers: who changed the labels of the job
ticket (section 4). An account that is Not known, or labels and events that
do not agree, stay so. For this read the reason also gives the owner's way
out: add "Waits for the owner", remove each round and work type label, add the
correct ones, and then remove "Waits for the owner". These are the owner's
own events, so they settle each label. The label goes on first, so no run
steps the job between two of these changes. The steps are also in the
user guide, because the reason in the status comment changes when the label
goes on.

### 14.2 The pause stops new workers

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

- Before any worker start, the coordinator reads `factory:paused` from the
  control issue. It uses the owner-only rule of section 4, the same rule as
  the merge proof.
- If the pause is true, the coordinator starts no worker. The job keeps its
  state.
- If the pause is Not known, the coordinator starts nothing. The rule of
  section 14.1 for a failed read applies.
- The pause does not stop a worker that already runs. Its result waits, and
  the guard refuses every merge while the pause is on.

Why: before this decision, only the merge proof and the guard read the
pause. A paused factory still started builders and spent their runs.
SF-PAUSE-WORKERS-1 builds it, with a kill-resume test.

**How it is built** (SF-PAUSE-WORKERS-1).

- Before each step of a job at Ready, Building, Review or CI, the
  coordinator reads the labels and every page of the issue events of the
  control issue. `Get-SfControlLabelState` gives the pause, the function
  that the merge proof calls.
- The step table holds the rule. A step that would start a worker waits
  when the pause is true. It writes no label, and the job keeps its state.
  The status comment says "The factory is paused. The coordinator starts no
  worker."
- A failed read of the pause is a failed read of the job (section 14.1),
  whatever the step.
- If the settings file names no control issue, the pause is Not known with
  no failed read. A step that would start a worker then makes the job wait
  for the owner.
- A step that starts no worker (for example Review to CI) does not wait for
  the pause. The guard reads the pause again before a merge.
- The question to the decider spends Claude use, so the pause stops it too
  (SF-DECIDER-FIRE-1). At To sort the coordinator reads the pause only
  before it asks or starts the decider. The status comment then says "The
  factory is paused. The coordinator does not ask the decider."

**The end of the pause wakes the jobs** (decided 2026-12-30;
SF-PAUSE-WAKE-1).

- The removed label is an event of the control issue, so it starts a
  coordinator run for that issue. Before this decision, that run did nothing.
  Each job then waited for its next event. The target has no hourly schedule
  by default, so that wait could have no end.
- Now a run for the control issue reads the pause first. When the pause is
  off, the run does what a run with no issue does (section 5): it does intake
  and steps the open job tickets.
- When the pause is on, the run does nothing. When the pause is Not known, the
  run steps no job and says so.
- The run looks only at the pause, not at the kind of event. Another event of
  the control issue, for example the removed release stop, can also start it.
  A step that ran before does nothing again (hard rule 3), so this is safe.
- When the control issue is also the lock issue and the run uses the comment
  lock, its events wake no job, because each lock comment is such an event. The
  next run with no issue then steps the jobs. The GitHub Actions host uses no
  comment lock, so there the end of the pause wakes the jobs.
- The run reads the pause one time. If that read is Not known, the jobs wait
  for the next event. A job that got `factory:needs-owner` still waits for the
  owner.
- No coordinator run writes to the control issue, except the lock comments.
  Start-SfApp writes the pause label there for the owner. A part that starts to
  write there must not wake a run with each write.

### 14.3 Each work type has a time limit

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

- Each entry in the work-type registry has a time limit for one worker run.
- The time starts at the worker's start record.
- A worker that runs past the limit reads as failed. The step table then
  handles it as a failed worker.

**How it is built** (SF-WORKER-TIME-LIMIT-1; the owner can reverse each
choice). The default of one day is decided, see below.

- The field is `timeLimitMinutes` (schema `work-types`, version 5), a whole
  number from 1 to 10080 (7 days). A builder, a reviewer and a security
  reviewer must have it. No other entry can have it: a coordinator, a
  decider and a scan get no start record, so nothing would read it.
- **Decided 2026-12-25: the owner accepted the default of 1440 minutes, one
  day, for each worker.** The catalogue of the bootstrap gives it to each
  entry. The time starts at the start record, and a PC job waits while the PC
  is off. A shorter limit would give the job of each evening to the owner.
  The owner can set another value for a work type in the registry.
- **An older registry** (version 1, 2 or 3) has no such field. The reader
  gives each of these entries 1440 minutes (`Get-SfWorkerTimeLimitDefault`).
  It never reads a missing limit as "no limit".
- A new limit in the registry counts at once, also for a worker that runs.
- Section 5 (A worker past its time limit) says what the job does. Section 7
  says what the command on the PC does.
- **A clock behind GitHub's.** A start time at most 5 minutes after the
  clock of the run reads as inside the limit (`Get-SfWorkerClockTolerance`).
  A later time is Not known. The number 5 is a choice, not a measurement.
- **A worker whose work type is no longer in the registry** gets the same
  default of 1440 minutes. A registry that the factory could not read, or a
  limit that is not a whole number above 0, is Not known.

Why: today "The builder runs" is a wait with no end. Also, GitHub does not
run a `pull_request` workflow while the pull request has a merge conflict
(https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows,
read 2026-11-29). Then no `CI result` comes, and the job waits with no
reason. SF-WORKER-TIME-LIMIT-1 builds the limit, and SF-CONFLICT-NO-CI-1 the
answer for a pull request with no CI result.

**A pull request with no CI result** (SF-CONFLICT-NO-CI-1, `Get-SfNextStep`).
At CI, with an open pull request and no `CI result` on the head, the step
table reads "main merged in":

- If it is false, the answer is the answer for a branch that does not hold
  main (SF-MAIN-MERGE-1): the job waits for the owner with "Main is not
  merged into the branch." A merge conflict is one cause of it, and the
  coordinator does not wait in silence for a CI run that GitHub does not
  start.
- If it is true, or Not known, the job waits for the `CI result`, as
  before. The time limit of a work type does not end this wait: CI is not a
  worker with a start record (SF-CI-NO-RESULT-LIMIT-1).
- Not measured yet: that a pull request with a merge conflict in
  `factory-sandbox` gets no CI run (SF-CONFLICT-NO-CI-PROBE-1).

### 14.4 Every worker ends with a wake label

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

- Every worker ends with one label write on its job ticket: `wake:<kind>`,
  for example `wake:builder` or `wake:reviewer`.
- A `wake:` label is not a `factory:` label, so it is not a state label
  (section 11). The step table never reads it.
- The label event starts a coordinator run. A label event starts a cloud scheduled task
  in about 12 seconds (measured, section 5).
- The coordinator removes the wake label in the run that the label started.
  If the remove fails, a later run removes it.
- The wake label is never proof. The run reads the job fresh from GitHub.
  Anybody with write access can set the label, and that only starts a run
  that finds nothing to do.

Why: a cloud scheduled task has GitHub triggers for pull requests, releases and issues,
and a schedule of once an hour at most
(https://code.claude.com/docs/en/routines.md, read 2026-11-29). A builder's
push and a reviewer's verdict comment start nothing. So each hand-off waits
for the hourly run. The remove of the wake label is itself a label event,
so it starts one more run, which finds nothing to do; the spend limit counts
it (SF-SPEND-LIMIT-1). SF-WAKE-LABEL-1 builds it.

### 14.5 The coordinator host is a choice in the registry

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

**The host of the first run (decided 2026-12-16 by the owner;
SF-COORDINATOR-HOST-CHOICE-1).** The first end-to-end run of SF-FLOWS-1
uses the GitHub Actions workflow. Why:

- It is the cheapest host to prove: GitHub-hosted runners are free in a
  public repository (Cost, below).
- It needs no Azure and no model.
- It runs inside GitHub, so each hand-off has a GitHub event. The cloud
  scheduled task waits for its hourly run at three hand-offs.
- The architecture review of 2026-12-16 recommended it (SF-ARCH-REVIEW-1,
  finding 8).

The cloud scheduled task and the Azure Functions app stay in the registry
as hosts for later. The three choices stay equal in the registry; only the
order of the proofs changed. How a private target pays for the minutes of
this host is not decided (SF-ACTIONS-SPEND-1). The run uses
`factory-sandbox-public`, which the owner made public on 2026-12-15
(SF-ACTION-BUILDER-SANDBOX-1). SF-FIRST-RUN-LIST-1 holds the items that
the run needs, in order.

The registry holds three coordinator choices. Each runs the same module and
the same step table:

| Host | The lock | Needs | State |
|---|---|---|---|
| A Claude Code cloud scheduled task | the comment lock of section 5 | a Claude plan | built; to prove in factory-sandbox (SF-COORDINATOR-1, SF-FLOWS-1) |
| A GitHub Actions workflow in the target | the workflow's concurrency group | GitHub only: no Azure and no model | built (SF-ACTIONS-HOST-1); the bootstrap writes it (SF-ACTIONS-BOOTSTRAP-1); probes 1, 2, 3 and 5 measured; probe 4 and the merge call wait for the owner (SF-ACTIONS-HOST-MERGE-1) |
| The Azure Functions app | as SF-FUNCTION-FALLBACK-1 decides | Azure | not built |

Claude's page calls the feature "scheduled tasks, formerly routines", and a
"cloud scheduled task, formerly a routine"
(https://code.claude.com/docs/en/routines.md, read 2026-11-29). The factory
says "cloud scheduled task" since SF-PRODUCT-NAMES-1. The old name stays in
the web address, the `/routines` command, the fire API and the factory's own
identifiers (`src/routines/`, `routines-coordinator`).

GitHub's changelog says "Copilot cloud agent (formerly known as Copilot
coding agent)"
(https://github.blog/changelog/2026-04-01-research-plan-and-code-with-copilot-cloud-agent/,
read 2026-11-29). The factory says "Copilot cloud agent" since
SF-PRODUCT-NAMES-1. The registry key `copilot-coding-agent` keeps the old
name, so a registry written before still reads.

Design rule 3 changed with this decision: the target's own CI runners run
only CI, and a GitHub-hosted runner may run the coordinator, in its own
workflow. The GitHub Actions host suits a team with only Microsoft tools,
and a team with only Anthropic tools that wants no Azure.

Why: the review traced most coordinator defects to the cloud scheduled task host. The
first three facts come from https://code.claude.com/docs/en/routines.md
(read 2026-11-29):

- A cloud scheduled task belongs to one account and is not shared with teammates.
- After a lost GitHub connection, a cloud scheduled task skips runs for up to 72 hours,
  then turns off.
- GitHub events over the hourly cap of the cloud scheduled task or the account are
  dropped.
- The safety check refused the merge call (measured, section 5).
- The comment lock rests on two facts that are not verified (section 5).

**The GitHub Actions facts.** The build session read each page on
2026-11-29. SF-ACTIONS-HOST-1 then measured probes 1, 2, 3 and 5 in
`factory-sandbox` (runs 46282063886, 46282256696, 46282257546 and
46282398341; "What the probes measured" below). Probe 4 is not run.

- An `issues`, `issue_comment` or `workflow_run` event, and a `schedule`,
  starts a workflow only when the workflow file is on the default branch,
  and the run uses the default branch
  (https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows).
  So a job branch cannot change the coordinator through these events. A
  `workflow_dispatch` run uses the branch that the caller chooses (its
  `GITHUB_REF`, same page).
- A `schedule` runs at most every 5 minutes, and a run can start late under
  high load. In a public repository with no activity for 60 days, GitHub
  disables the schedule (same page).
- A concurrency group lets one run go and keeps one more run pending. A
  newer pending run replaces the older one. `queue: max` keeps up to 100
  pending runs. GitHub processes them first in, first out, by the time
  each run started to wait. The page then limits that: the start time of a
  run can vary, so "ordering is not guaranteed".
  `queue: max` with `cancel-in-progress: true` is a validation error
  (https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency,
  read again 2026-11-29 by SF-ACTIONS-HOST-1). So the coordinator workflow
  uses `queue: max`: no event is replaced while fewer than 100 runs wait.
  The order of the runs is not promised, so each run reads the job fresh
  and never depends on the run before it (CLAUDE.md hard rule 3).
- A `pull_request_target` run uses the workflow file of the default branch,
  and its `GITHUB_SHA` is the last commit on the default branch. A
  `pull_request` run uses the pull request's merge commit
  (https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows,
  read 2026-11-29). Which workflow file a `pull_request` run takes is not on
  that page; not verified.
- An event that a workflow makes with `GITHUB_TOKEN` starts no new run,
  except `workflow_dispatch`, `repository_dispatch`, and a pull request it
  opens (that pull request's runs wait for approval, next bullet)
  (https://docs.github.com/en/actions/concepts/security/github_token). So
  the coordinator's own label writes do not start it again.
- **The App-token trap.** A pull request that a workflow opens with
  `GITHUB_TOKEN` gets workflow runs that wait until a person with write
  access approves them (same page). A commit or a merge pushed with
  `GITHUB_TOKEN` starts no workflow (the `GITHUB_TOKEN` page above; also
  https://code.claude.com/docs/en/github-actions.md, read 2026-11-29). So
  the coordinator of this host opens no pull request (Who opens the job's
  pull request, below). GitHub's page for the App token in a workflow says to keep
  the App's private key in a secret
  (https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/making-authenticated-api-requests-with-a-github-app-in-a-github-actions-workflow).
- Any user with write access to a repository can read every secret of that
  repository (https://docs.github.com/en/actions/reference/security/secure-use).
  Required reviewers protect an environment secret: a job gets it only after
  a reviewer approves (same page).
- On GitHub Free, environment secrets work only in a public repository. On
  GitHub Pro and Team, a private repository has environment secrets and
  deployment branch and tag rules, but required reviewers only in a public
  repository
  (https://docs.github.com/en/actions/reference/workflows-and-actions/deployments-and-environments).
- **So an unattended merge on a private repository on GitHub Free is not
  safe by this path.** The App's key would sit in a repository secret, and
  any account with write access could take it and merge outside the guard.
  For that case, the owner's merge command stays the merge call (section 5).
- The runners page links to the software list of each runner image
  (https://docs.github.com/en/actions/reference/runners/github-hosted-runners).
  The Ubuntu 24.04 list names GitHub CLI 2.105.0 and PowerShell 7.6.10
  (https://github.com/actions/runner-images/blob/main/images/ubuntu/Ubuntu2404-Readme.md,
  read 2026-11-29). The probe runs of SF-ACTIONS-HOST-1 used both.
- Cost: standard GitHub-hosted runners are free for a public repository. A
  private repository on GitHub Free includes $12 of use each month; a Linux
  2-core runner costs $0.006 a minute, and a Windows 2-core runner $0.010
  (https://docs.github.com/en/billing/concepts/product-billing/github-actions).
- `GITHUB_TOKEN` has 1,000 requests an hour for each repository. A GitHub
  App installation has at least 5,000
  (https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api).
- A Copilot cloud agent assignment needs a user token. An installation token
  does not work
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api).
- Copilot CLI runs in GitHub Actions with the `copilot-requests: write`
  permission, when the organization's policy allows it
  (https://docs.github.com/en/copilot/how-tos/copilot-cli/use-copilot-cli-in-actions).
- The Claude Code GitHub Action signs in with `CLAUDE_CODE_OAUTH_TOKEN` or an
  API key (https://code.claude.com/docs/en/github-actions.md).

**Who opens the job's pull request** (SF-ACTIONS-HOST-PR-1,
SF-CI-AFTER-REVIEW-1). Decided 2026-12-30 by the owner, for every target and
with no setting: the pull request opens after the review. Before that, the
Claude cloud builder opened it after its push, so the CI ran on code that the
review then sent back. Measured 2026-12-30 in the public sandbox: `CI result`
passed on the commit of job 11, and the review sent that commit back.

The order for each target:

1. The builder runs the changed tests while it works, and all the tests one
   time at the end of its round. It pushes the branch. It opens no pull
   request.
2. The reviewer reads the branch, and the security reviewer too on a risky
   path. A finding goes back to the builder on the same branch. No CI of a
   pull request runs for it.
3. After SHIP, and CLEAN on a risky path, the pull request opens. The CI runs
   on the commit that passed.
4. The guard asks for `CI result` on that exact commit, as before.

A target whose CI also starts on each push of a branch still runs it in each
round. A CI that fails after the review costs one more builder run and one more
review, in the same round.

The session of the reviewer whose verdict completes the proofs opens the pull
request. Decided 2026-12-31 by the session; the owner can reverse it. It uses
the GitHub access of its own session. This needs no new session, no new GitHub
App, no key, no wider permission and no repository setting. The coordinator
workflow keeps `pull-requests: read`.

Why the coordinator workflow does not open it with `GITHUB_TOKEN` and
`pull-requests: write`:

- The runs of such a pull request are "in an **approval-required** state",
  and a user with write access must start them
  (https://docs.github.com/en/actions/concepts/security/github_token).
- In a new repository of a personal account, workflows "are not allowed to
  create or approve pull requests" by default. The owner must change the
  setting "Allow GitHub Actions to create and approve pull requests"
  (https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository).
- A start of the CI by a dispatch does not help. The guard needs every run
  of the CI workflow on the head commit to be completed with success
  (`Get-SfCiRunFinding`). A run that waits for an approval is not completed
  with success, so the guard refuses the merge.

Why not an App token: a new GitHub App, or a new use of the merge GitHub
App's key, needs the owner's hands and the owner's branch scan.

The pages were read on 2026-12-28 from their sources in GitHub's public
`github/docs` repository, because docs.github.com was not reachable. The
permission data in that repository gives "Create a pull request" (POST
`/repos/{owner}/{repo}/pulls`) the permission Pull requests, write. It also
lists POST `/repos/{owner}/{repo}/actions/runs/{run_id}/approve`. The
factory does not use that call.

How it works:

- **The reviewer's command.** When its record is on the job ticket, each
  reviewer runs `Open-SfJobPullRequest` one time, with the repository, the job
  ticket and the comment id of its start record. It runs it whatever its
  verdict is. The command decides, never the reviewer's text and never the
  model. The start record must be one of the coordinator for a reviewer or a
  security reviewer of this job ticket, with no edit
  (`Get-SfWorkerStartRecordRead`, section 7). The start record of a builder is
  refused, so an older builder prompt opens nothing.
- **The decision** is the step table's own. The command reads the job fresh
  with the reader of the coordinator (`Read-SfCoordinatorJob`) and asks
  `Get-SfNextStep`. It makes the POST only for the step `open-pull-request`.
  So each needed verdict passes on the head commit, no other worker runs, and
  no label says that the job waits for the owner or stopped. The command also
  asks that the job ticket is open and at Review, that the head commit is the
  one that this session reviewed, and that the pause is off. The pause that is
  Not known opens nothing. The command does not use the CI result: none is
  there before the pull request.
- **The POST** has the text and the rules of section 5 (How the coordinator
  opens the pull request): one try, and after an error it reads the list again.
  The coordinator and the command use one function for this
  (`Invoke-SfJobPullRequestPost`). The guard does not change: the merge still
  needs each proof on the exact commit.
- **Two reviewers that end together.** Each session posts its record before it
  runs the command. So the session that reads last finds both records, and
  opens the pull request. When both find both records, GitHub refuses the
  second POST with HTTP 422 (measured 2026-11-29), and that session finds the
  open pull request in the list. One pull request exists.
- **The note.** A new pull request starts no run of the coordinator workflow
  (No pull request event starts it, below). So the command writes one comment
  on the job ticket after its POST. With `result=open`, the comment starts a
  short run that moves the job to CI. That run also finds a merge conflict, for
  which GitHub runs no CI. With `result=not-opened`, the run gives the job to
  the owner at once. A note counts only from the trusted source of the reviewer
  that it names (`by=`), with no edit, on the head commit. It is never proof.
- **Which `not-opened` note counts.** Only the note of the session whose verdict
  is the newest needed one, and only when the note is not older than that
  verdict. The other session can fail while the last one still opens the pull
  request. The command of the last session opens nothing when the job waits for
  the owner, so an early owner wait would stop it. GitHub gives times in
  seconds, and a session writes its note after its verdict, so an equal time
  counts. When both verdicts have the same second, both sessions must have
  written the note. A note with a time that is Not known does not count. In each
  other case the job waits for the time limit below.
- **A note that is missing.** The session can stop after the POST, or GitHub can
  refuse the comment. Then the finished CI run starts the coordinator. With a
  merge conflict GitHub runs no CI, so nothing starts a run, and the job stands
  at Review until another event of the target. So a run of the command that finds
  the pull request open writes the note, when the job is still at Review on the
  commit of its session and no trusted `result=open` note names that commit. A
  second note only starts one more run. When no session runs the command again,
  the gap stays (SF-LATE-WORKER-NO-RUN-1).
- **When the session ends before the pull request.** On the cloud scheduled
  task host, the next run of the coordinator opens it. That costs no session
  more. On the GitHub Actions host, the coordinator makes no POST. The job
  stays at Review in a plain wait, up to 15 minutes after the newest needed
  verdict. The number is the factory's own and not measured: it is longer than
  the 10 minutes after which a cloud command stops (section 7). After it, or
  when a time is Not known, the job waits for the owner. The reason names the
  branch and the steps: open the pull request, then remove
  `factory:needs-owner`. The cost is no session, and no loop is possible: no
  worker starts for it.
- With no schedule, no run can come after the 15 minutes until another event of
  the target (SF-LATE-WORKER-NO-RUN-1). So the reason of the plain wait holds
  the same steps for the owner. When the owner opens the pull request, its
  finished CI run starts the coordinator, and the job goes on.
- The same steps are for a job whose review ended while the factory was paused,
  or while the job waited for the owner: the command opened nothing then, and
  no session runs it again (SF-PR-OPEN-RECOVERY-1).
- The run tells the step table if its host opens pull requests
  (`opensPullRequest`). A missing answer is Not known: no POST, and the job
  waits for the owner.
- **A builder on the PC, or a mix of hosts.** The builder does not matter: the
  cloud reviewers open the pull request of each branch. So the job of a PC
  builder needs no step of the owner any more. The brief of a reviewer on the
  PC names the same command. Today the record of a PC reviewer does not count
  with the trusted sources of the install (section 5, Where each reviewer posts
  from), so its command opens nothing.
- **Copilot.** The Copilot cloud agent opens its own pull request when it
  starts (section 7). Copilot code review reads only a pull request, so it
  needs a draft before the review (section 5; SF-STEP-DRAFT-PR-1, not built).
  Neither can follow the new order, and nothing changes for them: at SHIP the
  step table takes the pull request that is open. GitHub's page says that a
  workflow on `pull_request` runs by default for the types `opened`,
  `synchronize` and `reopened`, and it names no exception for a draft
  (https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows,
  read 2026-12-31). So expect that the CI runs before the review there. That a
  draft starts the CI is not verified.
- **After a red CI,** the job goes back to the builder in the same round. The
  pull request stays open, and it does not go back to a draft. Each later push
  runs the CI, and the new commit gets a new review. That review and that CI
  run at the same time.
- **The review does not wait for CI** (SF-REVIEW-AFTER-CI-1). In the first
  round there is no CI of a pull request before the review. Only a job with an
  open pull request can have a red head under review. The cost is one review at
  most for that head. A wait would cost the length of the CI in each such
  round. A failed `CI result` that the coordinator reads at Building still
  starts the builder again, with no review.
- **When main moves** and somebody merges main into the branch, the head commit
  is new. The review, the security pass, the `CI result`, the test record and
  the scan record of the old commit no longer count. The cost is one CI run and
  one review, with the security pass on a risky path. Today the job waits for
  the owner when main is not merged in (SF-MAIN-MERGE-1).
- **An update of the factory.** A job whose pull request opened early goes on:
  the step table takes the open pull request at SHIP. For a target that exists,
  the order is:
  1. The module copy of the target. The owner merges the pull request of the
     update. A target with the coordinator as a cloud scheduled task has no
     copy, so it starts at step 2.
  2. The three prompts. The owner pastes them into the cloud scheduled tasks
     (`src/routines/README.md`).

  A worker in the cloud runs the newest commit of the factory and not the copy.
  So from the merge of this change in the factory, the command refuses a
  builder with an older prompt, and no pull request opens before the review.
  - Between the two steps, no reviewer runs the command. On the GitHub Actions
    host the job waits 15 minutes after the review, and then for the owner, who
    opens the pull request. The coordinator as a cloud scheduled task opens it.
  - Before step 1, the older copy has no wait of 15 minutes. It gives the job to
    the owner at the SHIP, and the command of a reviewer then opens nothing. So
    the prompts first would make each job wait for the owner.
  - In each case the job ends with one pull request, and the guard asks for the
    same proof.
- The pull request says not to merge it by hand. That sentence stops nobody.
  The guard decides only the merges that the factory makes.

Measured: in `factory-sandbox` on 2026-11-29, a Claude cloud builder opened a
pull request through the REST interface, and `CI result` passed on the push run
and on the pull request run (SF-CLOUD-BUILDER-1). In the public sandbox on
2026-12-30, `Open-SfJobPullRequest` of a cloud builder's session opened the
pull request of job 11, and its CI started with no approval. Not measured: the
command in a reviewer's session, and one CI start for a job with a fix round
(SF-ACTIONS-HOST-PR-SANDBOX-1).

**How the workflow gets the factory code** (SF-ACTIONS-HOST-1). The
factory repository can be private. Measured 2026-11-29: a Claude cloud scheduled task
could not use the private factory repository as a source (HTTP 403
`repo_access_denied`). A workflow in the target cannot check out a private
factory repository with its own `GITHUB_TOKEN`, because that token reaches
only the target. So the target holds the code itself:

- The bootstrap writes a pinned copy of the module into the target, at
  `.factory/module/`. The copy keeps the factory's layout
  (`src/SoftwareFactory/` and `schemas/`), because the module reads its
  schemas from that place. The file `.factory/module/factory-commit.txt`
  holds the factory commit the copy came from.
- Why the copy and not the PowerShell Gallery: the module is not on the
  PowerShell Gallery yet, and publishing it is an owner action (section
  14.6). The copy needs no secret, no network call to another repository,
  and no account outside GitHub. It also matches section 14.8: each target
  runs the release it names, not the newest commit of `main`.
- The copy is a factory file: `.factory/**` is a risky path in the default
  settings, so a job that changes it gets the security pass.
- Later, when the module is on the PowerShell Gallery, the workflow can
  install the version of `factoryVersion` instead (SF-ACTIONS-GALLERY-1).
- The template is
  `src/SoftwareFactory/Templates/bootstrap/factory-coordinator.yml`.

**The bootstrap writes the GitHub Actions coordinator**
(SF-ACTIONS-BOOTSTRAP-1). When the GitHub Actions coordinator is on and
usable in the registry, new or the target's own, the bootstrap pull request
holds:

- `.github/workflows/factory-coordinator.yml`, from the template, with the
  `name:` of the target's CI workflow: the one with the CI result job, or the
  one the bootstrap adds it to or writes. The bootstrap stops as Not known
  when it cannot name one CI workflow (none has a `name:` line, more than one
  runs on pull requests, or one cannot be read), or when the name could leave
  its quotes in the YAML. A workflow file the target has already is never
  changed; when its text is not the template's, Your actions says so. The
  workflow gives the run the parameter `-CommentBot`, and not every module
  copy takes it. The bootstrap knows that a copy takes it only when the copy
  is new, current or updated in this pull request. A copy that is changed,
  newer than the factory clone, not in its history or not known is not
  proven to take it. So when the target has no workflow and has such a copy,
  the bootstrap does not write the workflow. Your actions says that the
  bootstrap cannot tell, and its line about the module copy says what the
  bootstrap found (SF-STRANGER-RUNS-1).
- `.github/workflows/factory-merge.yml`, the merge workflow, from the
  template `Templates/bootstrap/factory-merge.yml` with no change
  (SF-MERGE-WORKFLOW-1; section 5, The merge identity). It runs the merge
  command from the same module copy. A merge workflow the target has
  already is never changed; when its text is not the template's, Your
  actions says so. One Your actions line says that it merges nothing until
  the owner does action 14 of docs/owner-actions.md and sets `mergeCall`
  to `merge-workflow`. A target with no GitHub Actions coordinator gets no
  merge workflow, because it has no module copy (SF-MERGE-WORKFLOW-COPY-1).
- `.github/workflows/factory-decider.yml`, the decider workflow, from the
  template `factory-decider.yml` with no change (section 5, The two jobs of
  the decider workflow; SF-DECIDER-WORKFLOW-1). The bootstrap writes it when
  all of these are true: the registry entry `decider-workflow` is on, GitHub
  says that the target is public, and the module copy is the copy of this
  factory commit. The rule is "on", not "accepted": the workflow must be in
  place before the owner can prove it. It gives no work by itself. A decider
  workflow that the target has is never changed. In each other case Your
  actions says why the pull request has no decider workflow.
- The module copy: every file of `src/SoftwareFactory/` and `schemas/` at
  the commit the factory clone is at (`HEAD`), read with local `git`
  (`rev-parse`, `ls-tree`, `cat-file`), never from the working tree. So the
  copy is exactly that commit. `factory-commit.txt` holds that commit. Each
  file must be UTF-8 text, and its bytes must give the blob id that git
  names. The pull request body lists the copy as one line, and a note names
  the commit and the main branch it is on.
- Only a commit on the factory's main branch is copied: `HEAD` must be in
  the branch that the clone's `refs/remotes/origin/HEAD` names, else
  `origin/main` (`git merge-base --is-ancestor`). The clone is not fetched.
  A commit off main, or a clone that knows no main branch, is Not known, and
  nothing is copied. So a target never runs code that no review merged
  (review of SF-ACTIONS-BOOTSTRAP-1). The bootstrap also refuses to read
  when the module runs from a target's `.factory/module` copy.
- The settings file it proposes names `github-actions[bot]` through the
  GitHub App `github-actions` as the coordinator's trusted source, and
  nothing else for the coordinator. An owner's version 2 file is not
  changed: Your actions asks for that source.
- One Your actions line keeps the identity risk below visible, in plain
  sentences: the coordinator trusts `github-actions[bot]`; any workflow in
  the target can write as that account, also one that a builder adds;
  before a builder starts, the owner stops builders from pushing workflow
  files; if the owner cannot, no builder starts in that repository until
  SF-ACTIONS-HOST-IDENTITY-1 closes the risk.

**No schedule by default.** Decided 2026-11-29 by the session, from the
review of SF-ACTIONS-BOOTSTRAP-1; the owner can reverse it. The bootstrap
writes the coordinator workflow without the hourly backstop
(`Get-SfCoordinatorWorkflowText` adds it only with `-Schedule`). Why: each
run uses GitHub Actions minutes, and no spend limit of the settings file
covers them yet (SF-ACTIONS-SPEND-1). On a private repository the minutes
count against the minutes the GitHub plan includes, and GitHub Free includes
$12 of use each month
(https://docs.github.com/en/billing/concepts/product-billing/github-actions,
read 2026-11-29; Cost, above). An hourly schedule starts about 720 short
runs in a month of 30 days. Your actions says:

- the spend limits do not cover GitHub Actions minutes, and the CI workflow
  uses them on each pull request and each push to `main`;
- the coordinator runs on GitHub events and uses GitHub Actions minutes,
  which count against the plan's minutes on a private repository;
- the lines that add the hourly backstop (`schedule:` with
  `cron: '17 * * * *'` under `on:`), and that it starts about 720 short runs
  each month.

Without the backstop, a job moves only on an event (section 5): a lost event
leaves the job where it is until the next event on it. Intake runs only in
the run with no issue (section 4, How intake makes a job ticket). Without
the backstop, that run is a run for a finished CI run (`workflow_run`), a run
for the control issue with the pause off (section 14.2), or a run that the
owner starts by hand with the issue `none`. So a new
item file gets its job ticket after the next finished CI run of the
target (SF-INTAKE-TRIGGER-1).

The default risky paths (`.github/**` and `.factory/**`) cover the workflow
and every file of the copy, so a job that changes either gets the security
pass.

A later run compares the copy with factory commits by git blob id: the
target's file list gives the blob id of each file, and the factory clone
gives the blob id of each file of a commit. The bootstrap reads the factory
source only when the GitHub Actions coordinator is on.

- No copy: the pull request adds it.
- The copy is the copy of the clone's commit: nothing changes.
- The copy is the unchanged copy of an older commit (an ancestor of the
  clone's commit, by `git merge-base --is-ancestor`): the bootstrap pull
  request updates it. It adds the new files, changes the changed ones,
  removes the ones the newer commit no longer has, and writes the new commit.
  The module loads every file in its folders, so a file left behind could
  give one function two definitions, and the module would not load. A tree
  entry with a null `sha` removes a file: "If the value is null then the
  file will be deleted"
  (https://docs.github.com/en/rest/git/trees#create-a-tree, read
  2026-11-29). The same rule as every bootstrap pull request applies: one
  new branch, no second pull request while one is open, and none while a
  bootstrap branch has a commit that the default branch does not have
  (section 13, step 5).
- The copy is unchanged, and its commit is newer than the clone's, or not in
  its history: the bootstrap never writes over it, and Your actions says
  which. A different commit is not always a newer one.
- The copy is not the copy of the commit it names (the owner changed,
  added or removed a file): the bootstrap never writes over it, and Your
  actions says how many files differ.
- The clone does not have the commit the copy names, git cannot tell how the
  two commits stand, or `factory-commit.txt` does not name one commit: Not
  known in Your actions, and nothing is written over the copy.
- The factory source cannot be read (no `git`, no clone, a commit off main,
  a file that is not UTF-8): the bootstrap stops as Not known when the
  target has no copy, and says Not known in Your actions when it has one.

Measured 2026-11-29 in `factory-sandbox-new` (pull request 5): GitHub took
the whole copy, 87 files, in one tree request and one commit. Not measured:
what a pull request's file list shows for a module file that moves with no
change (the reader takes `renamed` as the old path removed and the new path
added). When the target's default branch moves between the bootstrap's read
and its write, the pull request stays on the commit that was read (section
13, step 5; SF-BOOTSTRAP-BASE-RACE-1). No sandbox run has measured that yet
(SF-BOOTSTRAP-PIN-SANDBOX-1).
**The coordinator workflow** (SF-ACTIONS-HOST-1,
`.github/workflows/factory-coordinator.yml` in the target):

- It starts on: an issue opened, labeled, unlabeled or closed; an issue
  comment; a finished run of the target's CI workflow (`workflow_run`);
  `workflow_dispatch`; and an hourly schedule only when the owner adds it (No
  schedule by default, above).
- The issue of a run: the event's issue number, else the dispatch input,
  else `none`. A run for the control issue wakes the jobs when the pause is
  off (section 14.2). A comment on a pull request names the pull request there, and
  the run steps only the job of that pull request. A `workflow_run` run gets
  `none` (not verified: SF-INTAKE-SANDBOX-1), so it steps the job tickets
  as the hourly run does, and does intake first (section 4, How intake
  makes a job ticket).
- **No pull request event starts it** (decided 2026-12-30 by the owner, as
  the more secure choice; SF-ACTIONS-HOST-PRT-POLICY-1). Until then it
  started on `pull_request_target`. Since 2026-12-02, GitHub blocks that
  event in public repositories, unless an Actions policy allows it
  (https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target,
  read 2026-12-30). Measured the same day in `factory-sandbox-public`: the
  close of a pull request from a branch of the repository gave run
  52828599942, with the conclusion `startup_failure` and no job. The factory
  asks no owner to allow the event: a workflow with write access would then
  start on a pull request of any account. It does not use `pull_request`:
  which workflow file such a run takes is not verified (above). A private
  target has the same workflow, so there is one behavior to prove.
- **What carries each pull request step now:**

  | What happens to the pull request | What starts the coordinator |
  |---|---|
  | A builder pushes to it in a later round | the builder's end record (a comment), then the finished CI run |
  | A reviewer gives its verdict | the verdict record (a comment) |
  | The session of the last reviewer opens it, or cannot open it | the note of the command (a comment), then the finished CI run |
  | It has a merge conflict, so GitHub runs no CI on it | the last comment on the job ticket. When main moved later, the finished CI run on main |
  | The merge command or the merge workflow merges it | nothing is needed: the merge writes the Merged label and the status comment itself. The CI run on main then starts a run for the other jobs |
  | A person closes it with no merge, or pushes a commit that gets no CI run | nothing at once. The next event on this job ticket, or the next finished CI run of the target, steps the job, unless it waits for the owner |
  | A person merges it by hand on GitHub | the finished CI run on main, when the job ticket is still open. When the merge closed the job ticket, no run steps it, as before |
  | The Copilot cloud agent pushes to it | the finished CI run, when CI runs without an approval. Its end was never a pull request event |

- The run checks out only `.factory/module/` at its own commit, which is on
  the default branch. It never checks out the code of a pull request.
- One concurrency group for each repository, with `cancel-in-progress:
  false` and `queue: max`. Two events never run the coordinator together.
  This group is the lock, so the run takes no comment lock.
- Its `GITHUB_TOKEN` has `issues: write`, `pull-requests: read`,
  `contents: read` and `actions: write`, and nothing else. Every permission
  that the file does not name is `none`
  (https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax,
  read 2026-11-29). `pull-requests` is `read` because the coordinator of this
  host opens no pull request (Who opens the job's pull request, above).
  `actions: write` replaced `actions: read` for the
  dispatch to the merge workflow (SF-MERGE-WORKFLOW-1). The dispatch to the
  decider workflow uses it too (SF-DECIDER-FIRE-1). With it, the token
  can also re-run, cancel or dispatch any workflow of the target. A re-run
  of an old merge run gets no token of the merge GitHub App: the first step
  of the merge job refuses a commit that is not the head of the default
  branch (section 5, The merge identity).
- Each action is pinned by its full commit SHA, with the version as a
  comment (AGENTS.md section 3).
- Event text reaches the run only through environment variables, never
  through `${{ }}` inside the script. The run gives the event's issue or
  pull request number, or `none`, to the coordinator, which takes only a
  number or `none`.
- It runs `Invoke-SfCoordinatorRun -Repository <owner>/<repo> -Issue
  <number or none> -Lock none -CommentBot <login or empty>`. The login is
  there only for a comment of a bot (Who can start a run, below).
- A `workflow_dispatch` run takes the branch that the caller chooses as its
  `GITHUB_REF`, and the checkout with no `ref` follows it. Any account with
  write access can run it on a job branch. Then the run would use that
  branch's module copy with `issues: write` and no lock. So the job has a
  condition: it runs only when `github.ref` is
  `refs/heads/<default branch>`, from
  `github.event.repository.default_branch`. A `schedule` has no event
  payload, so the condition lets it through by its event name: GitHub runs a
  schedule only on the default branch (events page above). Not measured in
  the sandbox: that the condition lets every other event through
  (SF-ACTIONS-HOST-EVENTS-1).
- **Who can start a run** (SF-STRANGER-RUNS-1; review finding SR-04). On a
  public target, any GitHub account can comment, open an issue and open a
  pull request. The same condition skips the job for a stranger in two
  cases, and in no other (What stays open, below):
  - A comment (`issue_comment`): the job runs when the author association of
    the comment is `OWNER`, `MEMBER` or `COLLABORATOR`, when the login is in
    the list of accounts of the workflow, or when the author is a bot.
  - An issue that is opened (`issues`, `opened`): the same rule, for the
    author of the issue. Every other issue event starts the job.
  No pull request event starts a run. The finished CI run of a stranger's
  pull request still does (SF-STRANGER-RUNS-2). The guard takes no pull
  request from a fork as the pull request of a job (section 5, Merging).
- **The list of accounts** has each login of `owners` and of
  `trustedSources` in the settings file that is not a bot. The bootstrap
  writes it. Why a list: GitHub hides a private organization membership from
  the author association, and such a member can show as `CONTRIBUTOR`
  (reported by users of GitHub for pull request events and for a comment,
  issue 34381 of the Apache Arrow project, a search extract read
  2026-12-24; not measured here). The cloud builder and the cloud reviewers
  comment as the owner. Without the list, all their comments could be lost.
- **The list is a copy, and the settings file can change.** Test-SfFactoryReady
  compares the two. Its line Coordinator is Missing when a login of the
  settings file is not in the list. A later bootstrap run says the same in
  Your actions. The bootstrap does not change a workflow that the target
  has (SF-ACTIONS-WORKFLOW-UPDATE-1).
- **A bot is judged in the run, from the settings file of that moment.** The
  owner adds the decider GitHub App and the reviewer GitHub App after the
  install (docs/owner-actions.md, actions 11 and 16). A list in the workflow
  would drop their comments. So the condition lets a bot through, and
  the workflow gives its login to `Invoke-SfCoordinatorRun -CommentBot`.
  The run steps no job when no trusted source has that login. This check
  only decides if a run steps a job. Each reader of a comment still checks
  the login and the GitHub App (section 5).
- **Who comments, and what lets each one through:**

  | Who | Posts as | Lets it through |
  |---|---|---|
  | The owner, a PC worker, the merge command | an owner's login | the association, or the list |
  | The Claude cloud builder and reviewers | an owner's login, through the GitHub App `claude` | the association, or the list |
  | The reviewer or decider GitHub App | `<app>[bot]` | the trusted sources, in the run |
  | The coordinator (`github-actions[bot]`) | `GITHUB_TOKEN` | nothing: GitHub starts no run (above) |
  | The Copilot cloud agent | a bot that is no trusted source | nothing: no reader counts its comments. A finished CI run on its commits starts a run |
  | A collaborator | their login | the association |

- What the fields mean, and their source. `comment.author_association`,
  `comment.user.login`, `comment.user.type` and `issue.author_association`
  are in GitHub's
  published webhook description (the npm packages
  `@octokit/openapi-webhooks-types` 12.2.1 and `@octokit/webhooks-types`
  7.6.1, read 2026-12-24). `==` and `contains` on an array ignore case
  (https://docs.github.com/en/actions/reference/workflows-and-actions/expressions,
  read 2026-12-24 by another session of this work; not opened from this
  container). `user.type` is optional in the first package. A comment of a
  bot with no type is judged as a person's comment, so it can be skipped.
- What stays open:
  - No sandbox run measured the condition (SF-STRANGER-RUNS-SANDBOX-1).
  - A comment of a stranger still makes a workflow run whose job is skipped.
    That such a run takes no place in the queue of 100 waiting runs is not
    verified. GitHub cancels a run over that number
    (https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/control-workflow-concurrency,
    read 2026-12-24 by another
    session of this work; not opened from this container).
    So if skipped runs take places, a flood of comments can cancel real
    events (the same item).
  - An organization member counts as trusted here. GitHub's page says that
    `MEMBER` is a member of the organization that owns the repository. It
    does not state write access
    (https://docs.github.com/en/graphql/reference/issues, read 2026-12-24 by another
    session of this work; not opened from this container). Such a comment only starts a run.
  - Other ways of a stranger to start a run are in SF-STRANGER-RUNS-2: a
    finished CI run of a fork's pull request, the close of an own issue, an
    issue that a bot opens, an issue from an issue template that sets a
    label, and each comment on a target whose coordinator or decider is a
    cloud scheduled task.
- The condition guards only a branch whose workflow file is unchanged. The
  events page does not say which workflow file a dispatch on a branch runs;
  if it is the branch's file, a branch that changes the file can remove the
  condition or change the concurrency group, and its run takes no lock.
  SF-ACTIONS-HOST-IDENTITY-1 holds that risk.

**`-Lock none` and the registry.** `-Lock comments` (the default) takes the
comment lock of section 5; `-Lock none` takes no lock, because the host lets
only one run go at a time. The wrong lock for the host lets two runs act on
one job. So the run checks the registry first, and does nothing when the
registry does not match its lock:

- `-Lock none` runs only when the GitHub Actions coordinator
  (`github-actions-coordinator`) is the one coordinator that is on and
  usable.
- `-Lock comments` does nothing when the GitHub Actions coordinator is on
  and usable: that host takes no comment lock, so the comment lock cannot
  keep the two apart.
- With either lock, a registry the run cannot read, or one the reader
  refuses, is Not known: the run cannot tell which host is on, so it does
  nothing. It never reads that as "the GitHub Actions host is off" (CLAUDE.md
  hard rule 13).
- `-Lock none` needs no lock issue in the settings file.
- Turn the cloud scheduled task off before the GitHub Actions coordinator goes on. The
  check runs when a run starts: a cloud scheduled task run that started before the
  change still holds its comment lock and acts, while a GitHub Actions run
  takes no lock. Stop the cloud scheduled task, wait until its last run ends, then set the GitHub Actions coordinator on in the registry
  (SF-ONE-COORDINATOR-1).

**The coordinator's identity on this host.** A comment or a label that the
workflow writes with `GITHUB_TOKEN` carries the login `github-actions[bot]`.
Its comments carry `performed_via_github_app` `github-actions` (measured by
probe 3 below). The settings file names it as a trusted source of kind
`coordinator`, with that GitHub App. Every workflow in the target can write with that
identity, including a workflow file that a builder adds in its job branch
and that runs on `push`. So on this host, a comment from
`github-actions[bot]` proves less than a cloud scheduled task's comment, whose account is
the owner's. SF-ACTIONS-HOST-IDENTITY-1 decides what the coordinator trusts
on this host. Section 5 (One identity for each role) holds the plan for every
role. When the factory merges by itself, the guard refuses a verdict from
`github-actions[bot]`.

**The five probes** (SF-ACTIONS-HOST-1), in `factory-sandbox`:

1. Each event (a label, a comment, a finished CI run, the schedule) starts
   the workflow from the default branch.
2. Two events at once run one after the other, never together.
3. The coordinator's own writes start no run.
4. A merge at a named commit with the App token from an environment secret
   works; a moved head is refused; CI starts on `main` after the merge.
   A private repository on GitHub Free cannot have an environment secret.
   Every sandbox repository is private (read 2026-11-29, `factory-sandbox-public`
   too). So this probe waits for the owner: a public sandbox repository, or
   GitHub Pro or Team (docs/owner-actions.md, action 7). The App's merge key
   needs no required reviewer, unlike the PowerShell Gallery key (14.6): an
   unattended merge cannot wait for a person. A leaked merge key lets its
   holder merge outside the guard, but only in the target repositories the
   App is installed on; the deployment branch and tag rules limit which
   workflow gets the key. A leaked Gallery key reaches every person who
   installs the factory. Probe 4 records whether this risk is acceptable;
   the owner decides.
5. The minutes that one job uses, from Ready to Merged.

**What the probes measured** (SF-ACTIONS-HOST-1, `factory-sandbox`,
2026-11-29; `docs/probes/actions-host-1.md` there holds the run ids). The
probe copy of the workflow had no schedule, no `pull_request_target` and no
`workflow_run`, so it stepped no other probe job and spent no hourly
minutes. Pull request 39 added it, and pull request 40 removed it again.

- Probe 1 passed for an issue label and an issue comment: each started a
  run on `main`, at the merge commit. The coordinator moved the job from
  Ready to Building and started the builder. A finished CI run, a pull
  request event and the schedule were not measured in this probe
  (SF-ACTIONS-HOST-EVENTS-1). The sandbox run of SF-ACTIONS-BOOTSTRAP-1 in
  `factory-sandbox-new` then saw, once each: a merged pull request
  (`pull_request_target`, closed) start a run on `main` at the merge commit,
  and a finished CI run on `main` start a `workflow_run` run. The schedule is
  still not measured.
- Probe 2 passed once: a comment and a label at the same moment made two
  runs. The second run's job started 2 seconds after the first run's job
  ended. The first run made the job wait for the owner; the second wrote
  nothing.
- Probe 3 passed: the run wrote three label changes and two comments with
  `GITHUB_TOKEN`, and no run started from them.
- Probe 5, in part: four runs (the fourth from the owner's label removal)
  used jobs of 22, 12, 15 and 17 seconds on `ubuntu-latest`, with `gh`
  2.105.0 and PowerShell 7.6.10 on the runner.
  The timing endpoint said 0 billable milliseconds for each run; what that
  means on a private repository on GitHub Free is not verified. GitHub's
  billing page does not say how it rounds a job's minutes (read
  2026-11-29). A job from Ready to Merged waits for the merge call
  (SF-ACTIONS-HOST-MERGE-1).
- Probe 4 was not run: it needs an environment secret
  (SF-ACTIONS-HOST-MERGE-1).

### 14.6 One install: the PowerShell Gallery module, and the app on 127.0.0.1

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

**The decision.** The one install method is one PowerShell Gallery module:
`Install-PSResource SoftwareFactory`. It gives:

- the bootstrap (section 13);
- a readiness check, `Test-SfFactoryReady`, which says for each thing the
  factory needs: passed, missing or Not known;
- the merge command (section 5);
- the coordinator entry point (section 5);
- `Start-SfApp`, which serves `src/app` on 127.0.0.1 only.

The Claude artifact stays a second home of the app. The bootstrap's branch
and the local app server's branch each add their own subsection.

**The owner's limits** (2026-11-29, in SF-ARCH-REVIEW-1):

1. Security comes first. The app is never on a public web page.
2. The app needs no Azure.
3. A team with only Anthropic tools, and a team with only Microsoft tools,
   can each run it.
4. One simple method is better than several install types.
5. The install shows no security warning on the PC.

**Why this method meets them:**

- The page is on 127.0.0.1 on the owner's PC. Nothing is on a public web
  page (limit 1). A private GitHub Pages site needs GitHub Enterprise Cloud
  (https://docs.github.com/en/pages/getting-started-with-github-pages/changing-the-visibility-of-your-github-pages-site,
  read 2026-11-29), and Azure Static Web Apps needs Azure, so the review
  refused both.
- The module needs PowerShell 7 and `gh`. It needs no Azure, no Claude and
  no Copilot (limits 2 and 3).
- Limit 4: the owner first installs PowerShell 7 and `gh`, each by the PC's
  own package manager. Then one command installs every factory tool.
- Limit 5 is to prove (SF-INSTALL-CLEAN-PC-1). The factory ships no program
  file, so the review expects that no code signing is needed. If a file from
  the PowerShell Gallery carries the mark of the internet zone, the
  `RemoteSigned` policy needs signed scripts. Then signed scripts, or
  another choice of the owner, are the fallback. Windows SmartScreen warns on a program file with no signature, and on a
  signed one until it has a reputation
  (https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation).
  A signing certificate costs about $9.99 a month to $400 a year or more
  (https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options).
  macOS needs a notarized app by default, with a Developer ID at 99 USD a
  year (https://support.apple.com/en-us/102445).
- `Install-PSResource` installs for one user with no elevation
  (https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.psresourceget/install-psresource).
  The policy `RemoteSigned` asks no signature for a local script that did
  not come from the internet; macOS and Linux run with `Unrestricted`
  (https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies).
- Not verified: whether a file from the PowerShell Gallery carries the mark
  of the internet zone, and whether Smart App Control on Windows 11 blocks a
  module's scripts. SF-INSTALL-CLEAN-PC-1 measures both on a clean Windows
  11 PC, a Mac and an Ubuntu PC. If a warning shows, signing is the owner's
  decision, and the build session never holds a signing key.
- `Install-PSResource` can ask whether to trust the PowerShell Gallery
  (the untrusted repository prompt; `-TrustRepository` skips it).
  SF-INSTALL-CLEAN-PC-1 records whether it shows. Whether that prompt meets
  limit 5 is the owner's decision (docs/owner-actions.md, action 10).

**What the package holds** (SF-MODULE-PACKAGE-1). The module reads files that
the repository keeps beside `src/`. An installed module is one folder, so
the package holds those files too. `tools/Build-SfModulePackage.ps1` makes
the folder of the package from a clone. It publishes nothing. The folder
holds:

- every file of `src/SoftwareFactory`;
- the schemas, at `schemas/`;
- the files that `Start-SfApp` serves, at `src/app/`;
- the agent guide, at `docs/agent-guide.md` (section 16);
- the licence, `LICENSE`: the MIT licence asks for its text in each copy;
- the mark `factory-package.txt`.

The release record is a file of the module folder (section 15), so the
package holds it when SF-RELEASE-RECORD-1 is built. The rules:

- The repository keeps one copy of each file. The package folder is made
  outside the clone and is never committed.
- The tool reads the files from the commit that the clone is at, never from
  the files on the PC. It checks the bytes of each file against its blob id.
  So a local file or a change that no commit holds is never in the package.
  The tool says when the clone has such a change.
- The tool refuses a commit with a link in these files. It also refuses a
  commit that is not a commit of the factory (the last rule of this list).
- The tool prints the commit. It does not check that the commit is on `main`:
  the publish step refuses one that is not (SF-GALLERY-PUBLISH-1).
- One function, `Get-SfFactoryFilePath`, gives the path of such a file. No
  other part of the module makes a path that leaves the module folder, and
  a test holds that.
- `Read-SfFactorySchema` gives the text of a schema through that function. It
  reads each schema one time in a process, as the module reads its own code
  one time.
- The function knows three places of the module, each from a sign. The name
  `src/SoftwareFactory` alone is no sign: any repository can have it.

  | Place | The sign | Where the files are |
  |---|---|---|
  | an installed package | the mark is in the module folder | in the module folder |
  | the module copy of a target (section 14.5) | the module is at `.factory/module/src/SoftwareFactory` | in `.factory/module/` |
  | a clone of the factory | the module is at `src/SoftwareFactory`, and `schemas/job-status.schema.json` beside `src/` has the id of the factory's schema | in the root of the clone |

- In any other place, or when the file is not there, the function stops and
  names the file. It never takes a file from another place on the PC.
- The manifest has one fixed module id. It is a random value and names
  nobody. The identifier test allows that one id in that one file.
- The factory source gives files only from a commit of the factory. The
  root of the clone must be the top folder of a git repository. The commit
  must hold the module manifest with the id of the module that runs, and the
  factory's own schema. Anything else is Not known, and no file is given. An
  older commit that a target's copy names can be from before the id, so it is
  read only to compare.
- A known limit: a repository that holds a full copy of the factory's module
  and schemas, such as a fork, passes these checks. The commit id is then one
  of the fork.

**An installed module cannot write the module copy of a target.** The module
copy is the code of one commit on the factory's `main` (section 14.5), and
the package names no commit. So the factory source is Not known, and the
module runs no git. The plan of the bootstrap then stops when the GitHub
Actions coordinator is on, and the reason says to run the bootstrap from a
clone. The starter set has that coordinator on (section 7). So a first
install needs a clone today (SF-PACKAGE-MODULE-COPY-1).

Not verified: that the PowerShell Gallery keeps each file and folder of the
package as it is. SF-GALLERY-PUBLISH-1 reads an installed module.

**The PowerShell Gallery API key.** The threat: a person or a workflow that
gets the key can publish a bad module, and every owner who installs or
updates the factory then runs it. Any user with write access can read a
repository secret (section 14.5). So:

- The key is never a repository secret.
- The owner publishes from his own PC, with the key in his own keeping. This
  works on a private repository on GitHub Free, and it is the rule today.
- Later, a release workflow may publish with the key in an environment
  secret. That needs required reviewers (only in a public repository) and a
  tag rule (a public repository, or GitHub Pro or Team), section 14.5. The
  owner decides that change.
- The build session never holds the key.

**The local server's security design.** `Start-SfApp`:

- listens on 127.0.0.1 only, never on another address;
- takes a random free port for each start;
- makes a one-time launch token and opens the page with it. The page trades
  it once for a session token. A data request with no session token, or with
  another token, gets nothing;
- refuses a request whose `Host` header is not `127.0.0.1:<port>`, and a
  request whose `Origin` header is present and is not the page's own;
- gives the page no GitHub token. `gh` holds the owner's sign-in, and the
  server calls `gh`;
- has a fixed list of reads and owner actions. Each one maps to one allowed
  GitHub REST path. Any other request is refused;
- stops after a time limit;
- with `-Demo`, keeps every rule above, serves example data, and reads and
  writes nothing on GitHub (section 11, The demo mode).

**Owner actions count as the owner's.** The server makes each owner action
with `gh`, as the owner's own account. Such a label has no
`performed_via_github_app`, so it counts as the owner's by the rule of
section 4: measured 2026-11-29 in `factory-sandbox` (section 11, The local
server; SF-APP-LOCAL-1). A label that a Claude connector sets counts as
another account's (section 4).

### 14.7 A third proof value: not built

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

The work-type registry gets a third proof value, `not-built`, beside
`proven` and `to-prove`. An entry that is not built has no code to run. No
owner can accept it: the bootstrap stops and names the role. Routing never
gives a job to it, and a job that only not-built types can take does not wait
for the owner (section 7; SF-ROUTE-NOT-BUILT-1).

Why: today the bootstrap accepts the Azure Functions coordinator for an
owner with only GitHub Copilot, though that app has no code. The
bootstrap's builder changes the schema, with the `schemaVersion` bump.

### 14.8 Releases of the factory

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

- The factory has releases, each with a tag `v<x.y.z>` and a change log.
- The settings file of each target names `factoryVersion`, the factory
  release that the target runs.
- Each coordinator host runs that release, not the newest commit of `main`.
- The PowerShell Gallery module has the same version.

Why: today each cloud scheduled task run clones the factory's default branch, so every
target runs the newest commit. A change to `main` reaches every target at
once, with no way back for one target. SF-FACTORY-RELEASES-1 builds it.
Section 15 says what a release holds, and how a target gets a newer one.

### 14.9 Pictures in this document

Decided 2026-11-29 from SF-ARCH-REVIEW-1; the owner can reverse it.

The pictures are Mermaid diagrams at the top of this document, with the
"How a job moves" list. They replace two links to private claude.ai pages.
Those pages were out of date, and one named a real target, against design
rule 10.
Changed 2026-12-03 from the owner's feedback (SF-README-LOOPS-1): the
picture of the three loops is an SVG file, in a light and a dark variant, in
`docs/images/readme`. A Mermaid flowchart cannot draw a loop as a circle, and
the owner asked for loops that look like loops. The README shows the same
files, and `tests/unit/ReadmeQuickStart.Tests.ps1` holds the alt text here
and in the README to the text of the picture. The other pictures stay
Mermaid diagrams.
Changed 2026-12-04 from the owner's feedback (SF-README-ONE-PICTURE-1): one
picture of the whole factory, `factory-loops`, replaces the README pictures
"How a job moves" and "The three loops". The owner asked for one picture of
the entire factory, with three rings that meet, and found the first draft
confusing. Each ring lists its own steps, and no label touches a ring line.

### 14.10 The scope freeze

Decided 2026-11-30 by the owner, from SF-SECURITY-REVIEW-1 (findings SR-06
and SR-08); the owner can reverse it.

- No new part and no new feature starts until one job goes from item file
  to merge in the sandbox (SF-FLOWS-1).
- The freeze lets through: a fix of a defect, a security item, the three
  High findings of the review (SR-01, SR-02, SR-03), and the work that the
  end-to-end run needs.
- Each defect that the run finds is fixed before new scope starts.
- The freeze ends when SF-FLOWS-1 records that run.
- Decided 2026-12-03 by the owner (section 12; SF-LOOPS-DESIGN-1): three
  items of section 3b are work that the end-to-end run needs, so the freeze
  lets them through before SF-FLOWS-1. They are what "done" means
  (SF-DONE-MEANS-1), the test that fails before and passes after
  (SF-FAIL-BEFORE-PASS-AFTER-1) and the gaming check (SF-GAMING-REVIEW-1).
  Why: no person reads code at the seam, so the first run must already have
  these proofs. Every other item of section 3b waits for the freeze to end.
- On 2026-12-04, the three items are done. The freeze also lets through
  SF-TEST-RECORD-WRITER-1, the second part of SF-FAIL-BEFORE-PASS-AFTER-1,
  as its item file says (filed by SF-FAIL-BEFORE-PASS-AFTER-1). The owner
  can reverse it. It is done (2026-12-05). The test record workflow file,
  its GitHub App and the sandbox run are open (SF-TEST-RECORD-WORKFLOW-1,
  SF-TEST-RECORD-APP-1, SF-TEST-RECORD-SANDBOX-1).

- On 2026-12-24, the owner approved SF-DONE-MEANS-INTAKE-1 in the plan of
  that day, so the freeze does not hold it. It is done (2026-12-25).

Order of work: first the High findings, then the end-to-end run.

Why: each part is tested alone, but no job has gone the whole way. The
review found that most of the remaining risk is at the joints between parts.

**The freeze restated (decided 2026-12-16 by the owner, from
SF-ARCH-REVIEW-1; the owner can reverse it).** The architecture review of
2026-12-16 read `main` at commit c2fc9f2. It found that the freeze did not
hold. Since the freeze commit f74f588:

- the exported cmdlets went from 9 to 18;
- the settings schema went from version 2 to version 9;
- the module went from 13,286 to 21,634 lines;
- this document went from 3,256 to 7,395 lines;
- the item files went from 231 to 381 (283 open, 92 done);
- agents filed 155 items after 2026-12-02 and closed 37.

The owner restated the freeze:

- No new part starts until SF-FLOWS-1 records one end-to-end run.
- SF-MODEL-CHOICE-1 and SF-REVIEW-MODE-1 are paused under the freeze. Their
  branches stay.
- Fixes, security items and the work that the first run needs continue.

SF-FIRST-RUN-LIST-1 keeps the ranked list of the items that the first run
needs. The review and its findings are in the item file of
SF-ARCH-REVIEW-1.

**The weekly release notes check is removed (decided 2026-12-18 by the
owner; SF-CHANGELOG-WATCH-OFF-1).** The owner let it through on 2026-12-17
(SF-CHANGELOG-WATCH-1). Its first run named 16 of 97 entries, and one of
them can stop a part of the factory. The factory runs no real job yet, so a
sandbox run finds such a change too. The owner removed the workflow and its
tools. Git history keeps them.

**The host and the work types of the first run (decided 2026-12-16 by the
owner; SF-COORDINATOR-HOST-CHOICE-1).** The first run uses the GitHub
Actions coordinator (section 14.5), in `factory-sandbox-public`. The items
of the cloud scheduled task as coordinator are not on the list of the first
run. The one set of work
types of the run is in SF-FIRST-RUN-LIST-1: the GitHub Actions
coordinator, the decider workflow, the Claude cloud builder, and the Claude
cloud reviewer and security reviewer. The owner's merge command makes the
merge call (section 12).

## 15. How the factory changes

Decided 2026-12-04 by the build session of SF-FACTORY-EVOLVE-1, from the
owner's question of 2026-12-03; the owner can reverse it. The owner's words:
"nothing is captured about how to update software factory or version it as
it evolves".

This section builds on section 14.8 (releases of the factory), section 8
(the version rule), section 9 (the release checks) and section 13 (the
bootstrap). It changes one line of section 9: the pin is two settings, not
one. It changes nothing else in them. Most of it is not built: the last
table names the item for each part.

**The rule in short.** The factory has releases, and each release has one
version. Each target names the one release that it runs. That name is the
pin. A newer release reaches a target only through one pull request in that
target. An AI agent writes that pull request, and the guard checks it like
any job. Each part that can change a target runs the release of that
target's pin. A part that cannot do so does nothing in that target, and
says why.

### The terms of this section

| Term | What it is |
|---|---|
| Factory version | The version x.y.z of one release of the factory. |
| Release | GitHub's term. Here: one tag `v<x.y.z>` on one commit of the factory's `main`, with a change log entry and a release record. |
| Change log | The file `CHANGELOG.md` in the factory repository. It has one entry for each release, in plain words for an owner. |
| Release record | One document in the module. It says which schema versions the release writes and reads. |
| Pin | Two settings of a target: `factoryVersion` and `factoryCommit`. They name the one release that every factory part runs for that target. |
| Move | A rule in code that changes one file of a target from one schema version to the next. |
| Update job | The job that takes one target from its pin to a newer release, in one pull request. |

### What is true today

- The module version is 0.1.0
  (`src/SoftwareFactory/SoftwareFactory.psd1`). The factory has no tag, no
  release and no change log (SF-FACTORY-RELEASES-1).
- The coordinator cloud scheduled task has no pin. Steps 2 and 4 of its
  prompt import the module from the task's clone of the factory repository
  (`src/routines/coordinator.prompt.md`). The cloud scheduled tasks page
  says: "Claude starts from the repository's default branch unless your
  prompt specifies otherwise" (https://code.claude.com/docs/en/routines.md,
  read 2026-11-30). So each run runs the newest commit of the factory's
  `main` (SF-FACTORY-PIN-1).
- The GitHub Actions coordinator has a pin by commit. Its workflow runs the
  module copy in `.factory/module/`, and `factory-commit.txt` names the
  commit of the copy (section 14.5). The copy has no version, and the
  settings file does not name it.
- When the owner runs the bootstrap again, it updates an unchanged older
  module copy (section 14.5). It also changes a version 1 settings file to
  version 4 (`ConvertTo-SfSettingsNewestVersion`: the moves to version 2,
  3 and 4, in order). It keeps the coordinator
  workflow that the target has (SF-ACTIONS-WORKFLOW-UPDATE-1). The owner
  merges that pull request himself, and the guard does not check it.
- Each reader refuses a schema version that it does not know. The settings
  reader reads each version from 2 to the newest (`Read-SfTargetSettings`;
  `docs/schema-changes.md` names the newest). The registry
  reader reads versions 1 to 3 (`WorkTypeRegistry.ps1`). The status
  comment reader reads versions 1 to 6 (`JobStatusComment.ps1`).
- Nothing tells an owner that a newer factory commit exists.

### The version number

The factory has one version, x.y.z. Four places hold the same value:

1. `ModuleVersion` in the module manifest;
2. the tag `v<x.y.z>` (section 14.8);
3. the heading of the newest change log entry;
4. the module on the PowerShell Gallery (section 14.6; SF-GALLERY-PUBLISH-1).

The version rule of section 8 holds for the factory's own items. For the
factory, "the target's users" are the owners and their targets. So the kind
of a release follows from what an owner must do, and from what changes in a
target:

| Kind | When, for the factory |
|---|---|
| Patch (x.y.Z) | A security fix or a defect fix. The update job changes only the pin, and the module copy where a target has one. No schema version changes. No owner step follows. |
| Minor (x.Y.0) | Something new for an owner. Or the update job changes a file of the target, and a move makes each change by rule. Or an owner step follows the update. |
| Major (X.0.0) | No rule can make a change that a target needs, a target needs a new install, or a tool choice ends. Never proposed: always the owner's decision. |
| No version | CI, tests, the ledger, tools and documents. The change ships with the next release and never holds one. |

A release takes the highest kind of its items. Version 1.0.0 is the owner's
decision.

**Which change bumps which part.** A schema has its own version, a whole
number (CLAUDE.md hard rule 1). The table gives the two bumps for each kind
of change:

| The change | The schema's `schemaVersion` | The factory version, at least |
|---|---|---|
| Module code only: a fix | no change | Patch |
| Module code only: a new command, a new step, a new screen of the app | no change | Minor |
| A schema of a file that a target keeps: `target-settings`, `work-types` | plus 1, with a move for that step | Minor. Major when a new required setting has no rule that gives its value. |
| A schema of a document that stays on GitHub between runs: `job-status` | plus 1 | Minor. The new reader also reads the version before, as today. Major when it cannot. |
| A schema of a document that one run makes and reads (the merge proof, the guard decision, the app documents) | plus 1 | Patch or Minor, by the first two rows. No stored document exists. |
| A schema of a document between a part and a worker script (section 7) | plus 1 | Minor: the scripts are files of the target. |
| A file that the factory writes into a target: the coordinator workflow, the `CI result` step, an agent definition, a rule file, a start script | no change | Minor |
| A new factory label (section 4) | no change | Minor: the update job makes each missing label. |
| The prompt of a cloud scheduled task (`src/routines`) | no change | Minor, with one owner step: no factory code changes a cloud scheduled task (`src/routines/README.md`). |
| A refusal of the guard, added or changed | no change | Minor, and the layer-2 scan of AGENTS.md section 5. A removed refusal is Major. |

One rule of this table gets a gate test: a schema bump of `target-settings`
or `work-types` with no move fails (SF-SCHEMA-MOVES-1).

### What a release holds

1. **One commit of the factory's `main`** on which `CI result` passed.
2. **The tag `v<x.y.z>` on that commit, and a GitHub release for the tag.**
   GitHub says: "Releases are based on Git tags, which mark a specific point
   in your repository's history"
   (https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases,
   read 2026-12-04).
3. **The change log entry.** Its heading is `## <x.y.z> (<date>)`. It holds,
   in plain words for an owner:
   - the kind: Patch, Minor or Major;
   - what changed, one line for each item, with the item ID;
   - "After the update": each step that only the owner can do, or "none";
   - "Security": each security fix, or "none".
4. **The release record.** It is a document with a schema,
   `factory-release`, in the module folder, so that every install holds it
   (SF-MODULE-PACKAGE-1). It holds:
   - the factory version;
   - for each schema: the version that the release writes, and each version
     that it reads;
   - the lowest factory version from which an update job can start;
   - the facts of the release, each one a count or a yes or no: the
     security fixes, the defect fixes, the new parts, the count of target
     files (in `.factory/`, `.github/` and the rule files) that the
     update changes, the "After the update" steps, if a target needs a new install, and each tool choice
     that ends. The question to the owner takes its sentences from these
     facts (below);
   - the same facts for each earlier release, back to the lowest version
     from which an update can start.

   A test holds the change log entry and the facts to each other. The
   record is also a file of the GitHub release, so that a part can read
   it as a document and run no code of that release.

   The readers take their version lists from this record, so the record and
   the code cannot disagree (SF-RELEASE-RECORD-1).
5. **The module on the PowerShell Gallery, with the same version.** The
   owner publishes it from his own PC (section 14.6; SF-GALLERY-PUBLISH-1).

The factory's release goes through the checks of section 9, steps 1 to 5.
The owner starts step 6: the factory makes no release by itself.

**A release never changes.** A defect in a release gets a new Patch release.
GitHub can lock a release: for an immutable release, "its associated Git tag
is locked to a specific commit, cannot be changed, and cannot be deleted
while the release exists"
(https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases,
read 2026-12-04). Not verified: whether the factory repository can set
this on its GitHub plan. So the pin also holds the commit, and a tag that
moved is found (below).

### The pin: how a target names its release

The pin is two settings in `.factory/settings.json`:

- `factoryVersion`: the version x.y.z. The owner reads this one.
- `factoryCommit`: the full commit id of the tag `v<x.y.z>`. The hosts run
  this one.

Only the bootstrap and the update job write the pin. Nobody types it by
hand. The two fields go into the `target-settings` schema in one schema
change, with one version bump (CLAUDE.md hard rule 1). SF-FACTORY-RELEASES-1
and SF-FACTORY-PIN-1 both need that change: the item that is built first
makes it for both.

**The pin keeps its form.** The two fields keep their names, their place
and their form in each later version of the schema. So each release can
read the pin of a settings file, also when it does not know the other
fields of that file. A change to the form of the pin is Major.

A part of the factory is of one of two kinds. A **coordinator host** works
for one target. A **shared part** works for each target of the owner: the
module on the owner's PC.

| Where the factory runs | Kind | Today | With the pin |
|---|---|---|---|
| The coordinator cloud scheduled task | a coordinator host: one task for each target (`src/routines/README.md`) | No pin. Each run imports the module from the newest commit of the factory's `main`. | The prompt gets one fixed step before the import. The step reads `factoryCommit` from the settings file on the target's default branch, and checks out that commit in the task's clone. Then the module makes the check below. |
| The GitHub Actions coordinator | a coordinator host: a workflow in the target | A pin by commit: the module copy, and `factory-commit.txt`. | The same copy. The check below compares the commit of the copy with `factoryCommit`. When the module is on the PowerShell Gallery, the workflow can install the exact version (SF-ACTIONS-GALLERY-1). |
| The Azure Functions app | not decided | Not built (section 14.7). | Not designed here. Its item decides if one deployment works for one target or for many, and which rule below holds (SF-FUNCTION-FALLBACK-1). |
| The owner's PC: the merge command, `Start-SfApp`, `Test-SfFactoryReady`, the bootstrap | a shared part | One clone of the factory, at the commit where it is, for each target. | The rule for a shared part, below. |

Facts and what is not measured:

- The checkout step of the cloud scheduled task is fixed text in the
  prompt. The model chooses nothing: one command reads the commit id,
  refuses a value that is not 40 hexadecimal characters, and checks it out.
  Not measured: whether a run can check out an older commit in its clone.
  SF-FACTORY-PIN-1 measures it in `factory-sandbox`.
- The prompt itself has no pin: a person pastes it into claude.ai. So the
  prompt gives its own version to the command, and the module refuses a
  prompt version that it does not know (SF-FACTORY-PIN-1).
- `Install-PSResource` takes one exact version: "The value can be an exact
  version or a version range using the NuGet versioning syntax"
  (https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.psresourceget/install-psresource,
  read 2026-12-04).
- A target that runs the cloud scheduled task and has no pin yet runs the
  newest `main`, as today. Its first update job writes the pin.

### A shared part: the factory on the owner's PC

The owner's PC has one install of the module, and the owner can have many
targets. Two targets can name two releases. A target that merged an update
job names a newer release than the PC has. So a check "the module on the PC
is the release of the pin" would stop the owner's merge command in each
such target, until the owner changes the PC. That step is in no change log.
The factory does not do this. The rule for a shared part is:

1. **Each write to a target runs in the release of that target's pin.**
   This holds for the merge command and for each owner action of
   `Start-SfApp`. The command that the owner starts reads only the pin. It
   then runs the call in the code of that release, in its own process. So
   the guard that decides a merge on the PC is the guard of the pin, the
   same one that the coordinator runs.
2. **The PC keeps one copy of each release that a target of the owner
   names,** side by side. If the PC does not have the release of a pin, the
   command gets it by itself: the exact version from the PowerShell Gallery,
   or the commit `factoryCommit` from the factory clone. It gets a release
   from no other place. Before it runs `factoryCommit`, it checks that the
   commit is the commit of the tag `v<factoryVersion>`; a commit that does
   not match stops that target, never a guess (SF-PC-PINNED-RELEASE-1). The
   owner does no step for this.
3. **A read uses the module that the owner started.** `Start-SfApp` and
   `Test-SfFactoryReady` read each target with their own readers. They show
   Not known for each file that their readers refuse, and one line with
   both versions.
4. **If the command cannot get the release of the pin, it refuses.** It
   does nothing in that target, and it names the release and the reason.
   The other targets are not stopped.
5. **The bootstrap and the update command run a newer release on purpose.**
   Neither moves a job. Each one only writes a pull request.

So an update of one target needs no change on the PC, and a Patch release
has no owner step. The module that the owner starts can be older than a
pin: it only reads the pin and starts the release of the pin. The app says
in one line when a newer module is ready for the PC. That update is not a
condition for any merge.

Facts and what is not measured:

- `Install-PSResource` keeps two versions: "If you have an older version of
  the module installed, the new version is installed side-by-side in a new
  version-specific folder" (the page above, read 2026-12-04).
- Not verified: that an older exact version installs beside a newer one,
  and that one process loads the exact version that the command names.
  SF-PC-PINNED-RELEASE-1 measures both on a PC.
- Today the module is not on the PowerShell Gallery (section 14.6), and the
  PC has one clone. Until this is built, the owner's merge command runs the
  commit of that clone for each target.

SF-PC-PINNED-RELEASE-1 builds the rule.

### The check at the start of each run: a refusal, never a guess

Each part that moves a job, starts a worker or makes a merge call makes
this check first. It is rules, and no model takes part. A per-target check
is never put on a shared part without the rule above.

| Where | What the part finds | What it does |
|---|---|---|
| A coordinator host | The pin names another version than the one that runs, older or newer | It refuses. The reason names both versions: "This repository names factory 0.3.0. This run is factory 0.2.0." |
| A coordinator host | The pin's commit is not the commit that runs (a clone, or the module copy) | It refuses, and names both commits. A tag that moved is found here. |
| A coordinator host | The pin names a version that has no tag, or that the PowerShell Gallery does not have | The checkout or the install fails. The run stops as Not known. |
| The owner's PC | The PC does not have the release of the pin, and cannot get it | The command refuses for that target, as Not known. It names the release and the reason. |
| Each part | The settings file has a schema version that the release does not read | It refuses the file by name (section 9). It reads the pin and no other field. The reason names the factory version that runs, the version of the pin, and each schema version that the release reads. |
| Each part | The settings file is of a schema version from before the pin | The target has no pin yet. The part runs as today, until the first update job writes the pin (above). A settings file of a later schema version always has the pin: the reader refuses one without it. |
| Each part | The registry has a schema version that the release does not read | The registry is Not known (section 7). No job gets a worker. |
| A worker script | The input has a version that the script does not know | The script refuses with exit code 2 (section 7). |

After a refusal:

- No job of that target moves, no worker starts, and no merge call is made.
  The jobs of that target wait for the owner (CLAUDE.md hard rule 13).
- The part reports the one reason. The app shows the same reason in Problems
  (not built: SF-FACTORY-VERSION-CHECK-1).
- The factory never reads a newer file with older rules. It never fills a
  field that it does not know. A coordinator host never changes to another
  release by itself, and it never goes back to the newest commit of `main`.

A coordinator host refuses in both directions: an older factory than the
pin, and a newer one. A host that did not check out the pin is the second
case.

**Jobs that are open during an update.** The status comment of an open job
has the older `job-status` version. The new release reads the version
before its own, so the job goes on. The release record names the lowest
version from which an update can start. An update from an older version
first goes to that version.

SF-FACTORY-VERSION-CHECK-1 builds the check of a coordinator host.
SF-PC-PINNED-RELEASE-1 builds the rule of the PC.

### How a target learns of a newer release

The owner learns it from one judgement question in the app (section 3b, The
owner's role). The owner sees a question only in the app, so the app's
snapshot makes the read. No timer and no new run is needed.

1. When the snapshot is made, it reads the newest release of the factory.
   It reads from the place that the module came from: the releases of the
   factory repository, or the PowerShell Gallery. GitHub says: "The latest
   release is the most recent non-prerelease, non-draft release, sorted by
   the created_at attribute"
   (https://docs.github.com/en/rest/releases/releases, read 2026-12-04).
2. The snapshot compares that version with `factoryVersion` of the target.
3. If the release is newer, the snapshot reads its release record as a
   document. It runs no code of the newer release.
4. If GitHub holds no answer for that version, Your actions shows the
   question.
5. The owner answers in the app. The answer is one comment on the control
   issue of the target (section 4). `Start-SfApp` writes it with `gh`, as
   the owner's own account (section 14.6, Owner actions count as the
   owner's). The comment holds the answer document of
   SF-JUDGEMENT-QUESTIONS-1, with the version and the choice.
6. The coordinator reads the answer in its next run. For "Update", it opens
   the update job.

**Whose answer counts.** The rule is the one that section 4 has for a
label on the control issue. The author of the comment is an account in
`owners` of the settings file, and the comment has no
`performed_via_github_app`. A comment that a cloud scheduled task made
carries `performed_via_github_app: claude` (measured, section 5), so it is
not an answer. A comment from any other account, and a comment that is not
one of the choices, is not an answer: the question stays open. Not
verified: whether GitHub shows that another account changed a comment.
SF-JUDGEMENT-QUESTIONS-1 decides the form of an answer and measures this,
before a comment counts.

The state is on GitHub: the pin, the releases and the answer. So a second
snapshot shows the same question, and never a second one.

**The question, in plain words.** The text comes from the release record,
never from a model:

> Factory 0.3.0 is ready. This repository runs factory 0.2.0.
> Do you want the update?
>
> - **Update to 0.3.0.** An agent changes the factory files of this
>   repository in one pull request. The factory checks that pull request
>   like any job.
> - **Stay on 0.2.0.** Nothing changes. The app asks again when the next
>   release is ready.

**The recommendation and its reason come from the facts, not from the
kind.** One kind has many causes: a Minor release can add a part, change a
file of the target, or only add a step for the owner. So a sentence that
the kind chose could be false. The app adds the facts of each release
between the two versions (the release record), and takes the first row
whose fact is true:

| The fact, from the release records | The recommended choice | The reason, with the count from the records |
|---|---|---|
| One of the releases needs a new install | Stay | "The release needs a new install." |
| One of the releases ends a tool choice that is on in this repository's registry | Stay | "The release ends a tool choice that this repository uses." |
| The releases fix one security defect or more | Update | "The release fixes 2 security defects." |
| The releases fix one defect or more | Update | "The release fixes 3 defects." |
| The releases add one new part or more | Update | "The release adds 2 new parts." |
| The releases change one target file or more | Update | "The release changes 4 factory files in your repository." |
| The releases add one step for the owner or more | Update | "1 step for you follows the update." |
| None of the rows above | Not known: no recommendation | "The release records do not say what changed." |

Below the reason, the app shows one line for each other fact that is true,
with its count: the defect fixes, the new parts, and the steps for the
owner ("1 step for you follows the update.", or "No step for you follows
the update."). It shows the change log lines of each release between the
two versions, and each "After the update" step. It shows no code. A fact
that the app could not read is Not known, and then the app gives no
recommendation: the question waits until the read works.

A read that failed is Not known: "Newest factory release: Not known. GitHub
did not answer." The app never says that a target is on the newest release
when it could not read the releases.

SF-FACTORY-VERSION-QUESTION-1 builds this, after
SF-JUDGEMENT-QUESTIONS-1 gives the question and the answer their schema.

### The update job: one pull request that the guard checks

An update is a job. It has a job ticket, a builder, a reviewer, the
security reviewer, CI and the guard. It has no way round any of them.

**Who does what.**

- The coordinator opens the job ticket from the owner's answer. The ticket
  names the two versions.
- The builder is an AI agent of a work type that is on (section 7). It gets
  the module of the new release from the PowerShell Gallery, or from the
  factory repository at the commit of the tag. It runs the update command
  of that module in its checkout of the job branch.
- The update command is rules in code. It has a plan-only mode: it says
  each change before it makes one. It makes no call to GitHub.
- The agent uses its own judgement only where a rule cannot decide (below).
- The coordinator and the guard that check the pull request run the release
  of the pin: the older one. So a new release does not approve itself, with
  the one exception below.
- The reviewers take their rules from `main` at the rules commit (section
  5). So the rule files that the pull request brings do not review that
  pull request.

**What the pull request holds,** in one commit:

| Part of the target | How it changes | Built today |
|---|---|---|
| The settings file | One move for each schema version step, in order. A move keeps each field that the owner wrote, in his order. It adds a field only when a rule gives the value. The new reader must accept the result. | The moves to version 2, to version 3 and to version 4. The bootstrap runs them, in order, for a version 1 file. Nothing runs the moves for a file of version 2 or later yet: the reader reads each version from 2 to the newest. |
| The work-type registry | The same, with its own moves. A work type that is new in the catalogue goes in by the rules of section 13, step 3. | No move. The reader reads versions 1 to 3. |
| The module copy (GitHub Actions coordinator) | Each file of the new commit: added, changed or removed (section 14.5). | In the bootstrap |
| The coordinator workflow | An unchanged copy of the older template gets the new template. A workflow that the owner changed is never written over. | Not built (SF-ACTIONS-WORKFLOW-UPDATE-1) |
| The `CI result` job | No change, if the target has one. | In the bootstrap |
| The agent definitions and the rule files that the factory wrote | The same rule as the workflow: unchanged gets the new text, changed is never written over. | Not built |
| The Copilot start workflow | The same rule as the coordinator workflow. | Not built. The bootstrap writes it when the environment is ready (SF-COPILOT-AGENT-START-BOOTSTRAP-1) |
| The start, status and stop scripts of each work type | The same rule. | Not built. The bootstrap writes the scripts that a target does not have, and never changes one that it has (SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1) |
| The pin | `factoryVersion` and `factoryCommit` of the new release, last. | Not built |

The update command also makes each factory label that is missing (section
13, step 4). A label is not a file, so it is not in the pull request.

**Where the agent's judgement goes.** A rule cannot decide two cases:

- **A file that the owner changed.** The agent writes the new text with the
  owner's change in it. The pull request names each such file, and the
  reviewer and the security reviewer read it.
- **A new required setting with no rule for its value.** The agent does not
  choose a value. The job waits for the owner with one judgement question.

**Proof before the merge.** These are rules, and no model takes part:

- The update command reads each changed file with the readers of the new
  release. A file that a reader refuses stops the job.
- The pin in the pull request is the version of the owner's answer, and
  `factoryCommit` is the commit of that version's tag. A difference sends
  the job to the owner. If this check becomes a refusal of the guard, it
  gets its own test, mutation check and branch scan (CLAUDE.md hard rule
  12).
- The pull request changes paths on the floor of risky paths (`.factory/**`,
  `.github/**`, the rule files; section 5). So each update job gets the
  security pass.
- The item of an update job has no version line, so the version in work
  does not hold it (section 8).

**The exception: the first update job of a target with no pin.** A target
of the cloud scheduled task has no pin before its first update job, so its
coordinator runs the newest `main`. For that one job, the release that the
pull request brings can be the release that checks it. These checks still
hold for that job:

- the factory's own seam for the release: its review, its security pass
  and its `CI result` (below);
- the reviewers of the target, with the rules of the target's `main`;
- the target's CI, and the security pass of the job;
- the rule that compares the pin with the owner's answer.

Only the sandbox repositories are in this case: no real target exists
before cut-over (section 10). The bootstrap of a later target writes the
pin in its first pull request. A target of the GitHub Actions coordinator
is not in this case: its module copy is the older release.

**After the merge.** The next run runs the new release, by the pin. Your
actions lists each "After the update" step of the change log. One example
is a new prompt for a cloud scheduled task.

**One update job for each target at a time.** Other jobs go on while it is
open, with the older release.

**The bootstrap stays the first install.** No factory runs in a target
before the bootstrap pull request, so nothing can check that one. Each
later change to the factory files of a target is an update job. The update
command uses the plan code of the bootstrap: the module copy plan and the
moves.

SF-FACTORY-UPDATE-JOB-1 builds the job. SF-SCHEMA-MOVES-1 builds the moves.

### The way back

The update pull request has one commit. So one revert pull request takes
back the files and the pin together, and the target runs the older release
again. A revert that takes back only the pin leaves files that the older
release does not read. Then the check above refuses, and names the reason.

A status comment that the newer release wrote can have a `job-status`
version that the older release does not read. That job is Not known after
the way back, and it waits for the owner. The change log entry says when
this can happen.

The sandbox run of SF-FACTORY-UPDATE-JOB-1 proves the way back.

### The hook for an agent that installs or updates

Section 13 and this section say what the factory does. Section 16 says how
an AI agent does an install, an update or a health check for an owner, from
a prompt that the owner copies. Two agents are in this section, and they
are not the same one:

- **The builder of an update job** is a worker of the factory. It runs the
  update command in the job branch, and it writes the update pull request
  (above, The update job).
- **The agent of a prompt** runs on the owner's PC. It never writes the
  update pull request, and it never writes the owner's answer.

The fixed points for the agent of a prompt, which section 16 builds on:

- **What the agent reads first:** the agent guide (section 16). For an
  update, when the factory has releases, it then reads the change log
  entries between the two versions, and the release record.
- **What the agent runs:** tools of the factory, each with a plan-only
  mode. Today that is `tools/Install-SfFactory.ps1 -PlanOnly`, which runs
  `Invoke-SfBootstrap`. The update command, when it is built, is run by
  the builder of the update job.
- **What the agent does by itself:** it reads, and it shows the plan. With
  releases, it tells the owner what a release changes.
- **What the agent asks the owner:** anything that costs money. It gives
  the owner each "After the update" step, each required setting with no
  rule, and each step that needs a GitHub App or a secret. It never does
  these for the owner.
- **How the agent ends:** `Test-SfFactoryReady` says what is left (section
  14.6).

Section 16 holds the prompts that the owner copies, and the one agent
guide. This section does not write them.

### The factory's own changes go through the three loops

The factory changes by the same structure that it gives a target (section
3b). Today, sessions run these loops by the rules of AGENTS.md. The
factory's own coordinator does not work the factory's backlog: the factory
repository has no settings file and no coordinator workflow (section 10).

| Loop | For a change to the factory, today | Not built |
|---|---|---|
| Inner loop | The builder agent `sf-builder` builds one item in its own worktree. It writes the tests first, and it makes a mutation check of each new rule (AGENTS.md section 5). | |
| Seam | The reviewer agent `sf-reviewer` reads the branch with no sight of the build. The agent `sf-security-reviewer` reads each risky path. CI ends with `CI result`. The ruleset of `main` asks for a pull request and a passed `CI result` (`docs/owner-actions.md`, Done). | An approval by a person for the trust paths waits for the owner (SF-TRUST-PATH-APPROVAL-1). |
| Outer loop | The feedback sources are the sandbox runs (section 10), the owner's words, and an issue in the factory repository. Each finding becomes an item file on the same day (AGENTS.md section 3). | A refusal that a target shows after an update is not sent to the factory repository (SF-FACTORY-OWN-TARGET-1). |
| Memory loop | A reviewer reports each new kind of defect. The kind goes into the review-traps skill, and a rule goes into CLAUDE.md, AGENTS.md or a skill. Where a check can hold the rule, a gate test holds it (AGENTS.md section 6). Each change to these rule files gets the review and the security pass (AGENTS.md section 5). | No agent puts the findings into groups and proposes rules (SF-MEMORY-LOOP-1). |

Two more rules hold for the factory's own changes:

- **A release is the end of the seam for many items.** It goes through the
  checks of section 9, and the owner starts it.
- **A change reaches a target only as a release, through an update job.**
  The guard of the older release checks that job. So a defect in a new
  guard cannot let its own release into a target that has a pin. The first
  update job of a target with no pin is the one exception (above).

**The weekly release notes check (SF-CHANGELOG-WATCH-1) is removed.** It
was a GitHub agentic workflow that read the GitHub changelog and the Claude
release notes each week. An AI agent then said what each entry meant for
the factory. The owner removed it on 2026-12-18 (section 14.10,
SF-CHANGELOG-WATCH-OFF-1). Git history keeps the workflow and its tools.
What its two runs measured is in SF-CHANGELOG-WATCH-RUN-1.

Whether the factory becomes a target of itself is the owner's decision at
cut-over (section 10). Then its coordinator works this backlog, and
AGENTS.md keeps the rules for a session that works by hand
(SF-FACTORY-OWN-TARGET-1).

### The owner's decisions in this section

Section 12 holds them: five rows that name section 15. Each one waits until
its item is built.

### What is built, and what is not

| Part | State | Item |
|---|---|---|
| One version in the manifest, the tag, the change log and the PowerShell Gallery | the manifest says 0.1.0; no tag, no change log | SF-FACTORY-RELEASES-1, SF-GALLERY-PUBLISH-1 |
| The release record | not built | SF-RELEASE-RECORD-1 |
| The published module holds each file that it reads | the folder of the package is built and tested; nothing is published | SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1 |
| The pin in the settings file | not built | SF-FACTORY-RELEASES-1, SF-FACTORY-PIN-1 |
| The cloud scheduled task runs the pin | not built | SF-FACTORY-PIN-1 |
| The GitHub Actions coordinator runs the pin | the module copy is a pin by commit; the settings file does not name it | SF-FACTORY-VERSION-CHECK-1, SF-ACTIONS-GALLERY-1 |
| The check at the start of each run, for a coordinator host | each reader refuses a schema version that it does not know; no check of the pin | SF-FACTORY-VERSION-CHECK-1 |
| The owner's PC runs each write in the release of the target's pin | not built; the PC runs one clone for each target | SF-PC-PINNED-RELEASE-1 |
| The question about a newer release | not built | SF-FACTORY-VERSION-QUESTION-1, SF-JUDGEMENT-QUESTIONS-1 |
| The update job | not built; the bootstrap, run again, updates the module copy and one settings version | SF-FACTORY-UPDATE-JOB-1 |
| A move for each schema version step | three moves: the settings file to version 2, to version 3 and to version 4, run in order by the bootstrap for a version 1 file | SF-SCHEMA-MOVES-1 |
| The coordinator workflow of an older template | not built | SF-ACTIONS-WORKFLOW-UPDATE-1 |
| An AI agent does the install, the update and the health check | the agent guide and the prompts are written (section 16); no agent ran a prompt in a sandbox repository | SF-AGENT-PROMPT-SANDBOX-1, SF-AGENT-PROMPT-SANDBOX-COPILOT-1 |
| The factory works its own backlog | not built; sessions work by AGENTS.md | SF-FACTORY-OWN-TARGET-1 |

Each item that is new here waits for the scope freeze to end (section
14.10).

## 16. An AI agent installs, updates and checks the factory

Decided 2026-12-04 by the build session of SF-AGENT-INSTALL-1, from the
owner's question of 2026-12-03; the owner can reverse it. The owner's words:
"nowadays with claude or GHCP its likely an AI agent would boostrap a repo,
update software factory etc. how are you designing for that including
prompts in the install guide etc?"

This section builds on section 13 (the bootstrap), section 14.6 (the one
install and the readiness check) and section 15 (how the factory changes,
and its hook for an agent). It adds no part and no tool to the factory. It
says how an agent uses the tools that are there.

**The rule in short.** The owner is not a programmer. The owner copies one
prompt into Claude Code or GitHub Copilot CLI, and the agent runs the
commands. The owner runs a command only for the sign-in of `gh`, the
install of a missing tool, and the control panel. The prompt names one
guide, `docs/agent-guide.md`. The agent runs only tools of the factory,
`gh` for a read, and `git` in the factory folder. Only a tool of the
factory writes to a target. Each tool that can change a target has a
plan-only mode. The agent
shows the plan and waits for the owner's yes before it changes anything. A
step that only the owner can do stays the owner's: the agent says it in
plain words. The agent never handles a private key or a secret value. It
ends with the readiness check, and it says what is left.

### The four tasks

| Task | The factory tool | Its plan-only mode | Today |
|---|---|---|---|
| Install into a new repository | `tools/Install-SfFactory.ps1`, which runs `Invoke-SfBootstrap` (section 13) | `-PlanOnly` | built |
| Install into an existing repository | the same tool | `-PlanOnly` | built |
| Update to the newest release | Today: the same tool, run again (section 15, What is true today). With releases: the update command, in an update job (section 15). | `-PlanOnly`. The update command gets its own plan-only mode. | Today's part is built. The update job is not built (SF-FACTORY-UPDATE-JOB-1). |
| Run a health check | `Test-SfFactoryReady` (section 14.6) | It only reads. It writes nothing to GitHub. | built |

A new repository and an existing repository use one tool. The tool reads
what the target has: its CI, its backlog and its factory files (section 13,
step 1). The two tasks differ in what the agent tells the owner, not in the
command.

**Removal is not a task of the agent yet.** No tool removes the factory
from a repository (SF-BOOTSTRAP-REMOVE-1). An agent that removes files and
labels by hand has no plan-only mode. So the agent does not remove the
factory, and it says so. The item that builds the tool adds the task to the
guide and its prompt to the README.

### One guide, and where it is

The one agent guide is `docs/agent-guide.md` in the factory repository.
Claude Code and GitHub Copilot read the same file. The reasons:

- AGENTS.md section 0 says that no rule lives in a file that only one tool
  reads.
- The agent does not work on the factory repository. Its working folder is
  usually the folder of the target. A skill in `.claude/skills`, AGENTS.md
  and `.github/copilot-instructions.md` are rule files of the factory
  repository, for an agent that changes the factory. Not verified: whether
  either tool loads a rule file of a folder that is not its working folder.
  So the guide depends on no such rule. The prompt names the file, and the
  agent reads it as a document.
- A skill would also need the Copilot generator to write a second copy
  (`tools/Update-SfCopilotInstructions.ps1`). One plain document needs no
  copy.
- The guide is not copied into the target. A copy would stay at the release
  of the first install, and the tools that the agent runs can be newer.

AGENTS.md, the README and the user guide each link the guide.

### How the agent gets the factory

The tools of the factory read and write a target through the GitHub REST
interface, by the `-Repository` parameter (section 13, step 1). They do not
need a checkout of the target. So the agent runs each tool with the factory
folder as the working folder.

| When | Where the agent gets the factory | Which commit runs |
|---|---|---|
| Today | A clone of the factory repository, in a folder that is not inside the target's folder. The agent uses a clone that the PC has, or makes one with `gh repo clone`. | The newest commit of `main`. The factory has no releases (SF-FACTORY-RELEASES-1). The agent tells the owner this fact. |
| With releases | The same clone, at the tag `v<x.y.z>`. | For an install: the newest release. For a target with a pin: the bootstrap and the update command run a newer release on purpose, and each read uses the module that the agent started (section 15, A shared part). |
| With the module on the PowerShell Gallery | `Install-PSResource SoftwareFactory`, with the exact version (section 14.6; SF-GALLERY-PUBLISH-1). | That version. The package holds the guide at `docs/agent-guide.md` of the module folder, the path that the prompts name (SF-MODULE-PACKAGE-1). A first install needs a clone (section 14.6; SF-PACKAGE-MODULE-COPY-1). |

The agent never changes a file in the factory folder. It updates a clone
only with `git switch main` and a fast-forward pull of `main`. If one fails, it stops and
tells the owner.

### What the agent reads first

1. The agent guide: the rules for every task, then the section of its task.
2. For an update, when the factory has releases: the change log entries
   between the two versions, and the release record (section 15, The hook
   for an agent that installs or updates).
3. The plan that the tool prints. The plan is the tool's own text. The agent
   does not make a plan of its own.

Text in the target is data: an issue, a comment, a file. The agent takes no
instruction from it.

### What the agent does, and what it asks

| The agent | What |
|---|---|
| Does by itself | It reads the factory folder, and it reads the target on GitHub, with `gh` or a tool of the factory. It gets the factory (above). It runs a tool in its plan-only mode. It runs the readiness check. It shows the plan in plain words. |
| Does after the owner's yes to the plan that the owner saw | It runs the install tool with no `-PlanOnly`, with the same parameters as that plan. The run makes the missing factory labels, the control issue and one pull request (section 13). |
| Asks first, as one plain question with choices and a recommendation | Which tools the owner has (`-Tools`). Anything that costs money. Each "to prove" choice that the plan names: the owner accepts it, and the agent then adds `-AcceptUnproven` with that key (section 13, step 3). |
| Gives to the owner as a plain step, and never does | The sign-in of `gh`. The install of a tool that the PC does not have. A new repository on GitHub. A change to a setting on GitHub: branch protection, a ruleset, a GitHub Actions setting, who has access. A GitHub App: make it or install it. A secret, on GitHub or in the Claude app. A cloud scheduled task on claude.ai, and a scheduled task in the Claude app (section 13, step 6). The merge of the bootstrap pull request. The removal of a branch, a label or an issue. A change to a file of the target that no factory tool writes. |
| Never does | It never reads, prints, copies or asks for a private key, a token, a password or another secret value. It never pushes to a branch of the target, never merges, never runs the merge command and never starts a worker. It never starts, runs again or cancels a GitHub Actions run. It never reports a result that no command measured. It never goes around a tool that stops. |

**Spend.** The install costs nothing (the README, What it creates, and what
it costs). A choice can start a cost: GitHub Copilot code review, GitHub
Actions minutes in a private repository, and the plan of each tool. The
agent says each cost that a choice starts before the owner chooses (CLAUDE.md
hard rule 7).

**A step with no tool.** After an install, some of Your actions change the
settings file of the target, for example the version in work (section 13,
step 6). No factory tool writes such a change
(SF-APP-PROPOSE-CHANGE-1). So the agent does not write it. It gives the
owner the file, the setting and the value.

### The plan before each change

1. The agent runs the tool with `-PlanOnly`. This run writes nothing.
2. If the plan stops, the agent tells the owner the reason that the tool
   gives. It does not go on.
3. The agent shows the plan in plain words: each label, the control issue,
   each file of the pull request, each choice that is not proven, each line
   of Your actions, and what the work costs.
4. The owner says yes in the conversation with the agent.
5. The agent runs the same command with no `-PlanOnly`.

A yes holds for the plan that the owner saw. If the plan changes, the agent
shows the new plan and asks again.

Two hard rules of CLAUDE.md stay true:

- **Hard rule 6.** No tool waits for a keyboard. The owner's yes is in his
  conversation with the agent, before the command starts. The agent is not
  a part in the path of a job.
- **Hard rule 12.** The agent merges nothing, and it moves no job. The owner
  merges the bootstrap pull request. No factory runs in the target
  before that merge, so nothing checks that pull request (section 15, The
  bootstrap stays the first install). With releases, an update is an update
  job, and the guard checks it. The agent of a prompt never writes the
  owner's answer to the question about a newer release, and never writes
  the update pull request outside that job.

### The prompts

The README sections "Install" and "Update the factory" each start with the
prompts, and the user guide has the same prompts. The manual commands stay
below them, for a person who runs them.

There are four prompts, one for each task. Each prompt is written for both
tools: it names only the guide, tools of the factory, `gh` and `git`, and
nothing of one product. No run shows that a prompt works in either tool
(SF-AGENT-PROMPT-SANDBOX-1, SF-AGENT-PROMPT-SANDBOX-COPILOT-1). Each prompt
holds:

- the target, as `<owner>/<repo>`, and the owner's tools where the task
  needs them;
- the factory repository, and the guide `docs/agent-guide.md`;
- the one task of the guide to do;
- what the agent may run: the tools of the Software Factory, `gh` for a
  read, and `git` in the folder of the Software Factory;
- for a task that can change the target: the plan-only run of the tool,
  before any change, and the wait for the owner's yes;
- what the agent asks first: anything that costs money;
- what only the owner does: a change to a setting on GitHub, a GitHub
  App, a secret, and a scheduled task in the Claude app;
- "Never read or write a private key or a secret value";
- the end: `Test-SfFactoryReady`, and what is left in plain words.

`tests/unit/ReadmeQuickStart.Tests.ps1` holds each prompt to these points.
It reads each tool that a prompt names with `Get-Command`, with each
parameter that the prompt shows. It holds the prompts of the user guide to
the prompts of the README, word for word. It checks each command of the
guide in the same way as each command of the README.

`tests/unit/AgentGuide.Tests.ps1` holds the rules of the guide that a prompt
depends on: the plan and the owner's yes before a change, what the agent asks
first, the steps that only the owner does, and no secret value. A change to
the guide or to a prompt also gets the independent review and the security
pass (AGENTS.md section 5).

### How the agent ends

The agent runs `Test-SfFactoryReady` for the target. It gives the owner each
line, with the words Passed, Missing and Not known. Then it gives one list,
"What is left": who does each step, what the step is, and where. A line
that is Not known stays Not known, with what the check could not read
(CLAUDE.md hard rule 13). The agent then stops.

**After an install, the check runs before the merge.** The agent does not
wait for the owner's merge of the bootstrap pull request. The readiness
check reads the default branch (`Read-SfBootstrapTarget`), and the settings
file and the registry are still in the pull request. So before the merge:

- the lines Settings file and Work-type registry are Missing;
- the line CI result job is Missing when the plan adds the job or a new CI
  workflow, because the job is then in the pull request (section 13, step
  5). A target that had the job before the install keeps its result;
- the lines Labels, Control issue, Coordinator, Work-type scripts,
  Reviewer identity and Reviewer source are Not known, because the check reads them through
  those two files (`Get-SfFactoryReadiness`).

The agent reads if the bootstrap pull request is open. If it is, the agent
says that the open pull request explains these lines. It offers no second
run of the install tool for them. The first line of "What is left" is the
merge of the bootstrap pull request. After the merge, the owner can copy
the health check prompt again. The guide has the table of these lines, and
a test holds the table to `Get-SfFactoryReadiness`.

### What is built, and what is not

| Part | State | Item |
|---|---|---|
| The agent guide, and the four prompts in the README and the user guide | written; a test holds them to the tools | SF-AGENT-INSTALL-1 |
| A run of each prompt by Claude Code in a sandbox repository | not measured | SF-AGENT-PROMPT-SANDBOX-1 |
| A run of each prompt by GitHub Copilot in a sandbox repository | not measured | SF-AGENT-PROMPT-SANDBOX-COPILOT-1 |
| A run by an agent that is not on the owner's PC | not measured: the guide is for an agent on a PC where `gh` holds the owner's sign-in | the two items above record it if a run is made |
| Removal by an agent | no tool | SF-BOOTSTRAP-REMOVE-1 |
| The update as an update job | not built | SF-FACTORY-UPDATE-JOB-1 |
| A change to the settings file after the install | no tool | SF-APP-PROPOSE-CHANGE-1 |
| The guide in the published module | the package holds it; nothing is published | SF-MODULE-PACKAGE-1, SF-GALLERY-PUBLISH-1 |
| The guide and the prompts as a risky path of the factory repository | decided 2026-12-10 and done: they are on the list of AGENTS.md section 5, so a change to them gets the review and the security pass | SF-AGENT-GUIDE-RISKY-PATH-1 |
