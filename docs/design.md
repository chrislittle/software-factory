# Software Factory: design

Status: agreed design, 2026-11-28; revised 2026-11-29 (the factory names no
target, any set of tools, and a bootstrap: design rule 10 and section 13).
Every part is proven in the sandbox repositories before it touches a real
repository (section 10).

The plan page with the flows drawn: https://claude.ai/artifact/JeXst1jZqct9FACeU99tmN
The app mock-up: https://claude.ai/artifact/4X5URAtvgVRyXTvgLT646R

## 1. What it is

The Software Factory works the backlog of a repository with AI workers. Each
backlog item becomes a job. A builder builds it to a branch, reviewers check it,
CI runs, and the factory merges it when every gate passes. The owner is not a
programmer: he watches and acts from one app, and decides only what is his to
decide (scope, spend, releases, Azure, the layer-2 security scan).

The factory works on any repository on GitHub, new or existing, and with the
tools its owner has. It names no target. What is special to a target is in
that target's settings file (section 9), in the target's own repository. The
bootstrap (section 13) puts the factory into a repository. The first real
target is the owner's choice at cut-over (section 10).

## 2. Design rules

1. **The app is only the user interface.** It reads state, shows it, and writes
   the owner's actions to GitHub. Nothing that moves a job runs in it. The
   factory runs the same with the app closed.
2. **As little as possible depends on the owner's PC.** The aim is that the PC
   holds only the app. This is a long-term goal, not a rule: a work type that
   proves better on the PC stays on the PC, and its jobs wait while the PC is
   off.
3. **The CI runners are for CI only.** No coordinator, decider or worker runs on
   them.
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
9. **Swappable parts.** Work types, the decider and the CI runner kinds are
   entries in a registry. Adding or removing one does not change the rest.
10. **Any project, any tools.** The factory goes into a new or an existing
   repository by its bootstrap (section 13). It runs with the tools its owner
   has: Claude Code only, GitHub Copilot only, or both. A work type whose
   product is missing is off, and the routing rules skip it. Nothing in the
   factory names a target or a target's product; every target fact is a
   setting with a default.

## 3. The parts

| Part | What it is | Where it runs |
|---|---|---|
| Backlog item files | The spec and the record, one file per item, as today (`docs/backlog` in the target) | The target repository |
| Job tickets | One GitHub issue per job; labels hold the state; one status comment | GitHub, the target repository |
| Factory coordinator | Moves each job one step by a fixed table, starts workers, merges | First choice Claude Code routines; fallback an Azure Functions app (section 5) |
| Guard | Tested code that refuses any move without its proof | With the coordinator |
| Decider | Answers the judgement questions (section 6) | A Claude Code routine; fallback the Claude API |
| Workers | Builders and reviewers, by work type (section 7) | Their own places (section 7) |
| CI runners | The runners the target's CI uses, named in its settings file | GitHub-hosted, or the target's own |
| Software Factory app | The control panel (section 11) | The owner's PC |

## 4. A job ticket

The backlog file stays the spec. The issue carries the state. The pull request
joins them: one merge closes the issue and marks the item DONE.

- When a builder takes an item, its pull request adds one line to the item file:
  `> **Factory** | #<issue> |`.
- The issue text names the item file and says that file is the spec.
- Labels: `factory:to-sort`, `factory:ready`, `factory:building`,
  `factory:review`, `factory:ci`, `factory:needs-owner`, `factory:merged`,
  `factory:stopped`; `worker:<type>`; `risk:<path>`; `round:<n>`; `size:S|M|L`.
- One status comment, rewritten at each step: state, work type, CI runners,
  rounds, review and security results, CI result, whether the owner is needed,
  and for a merge the links to the review, the CI run and the commit checked.
- The pull request says `Closes #<issue>` and, at merge, sets the item DONE with
  its Done section and release note line.
- No state file is committed (two jobs must never change the same file).

## 4a. Features: a larger item split into parts

Most items are one job for one builder. A feature or a larger improvement is not:
it needs a design first, and then several parts that more than one builder can
build.

**Intake sorts the size.** The decider adds one more answer: one job / a feature
that needs a design. A feature item becomes a **parent** and does not go to a
builder.

**1. Design.** A planner (a Claude worker at high effort, with the target's
architecture document and rules) writes the design into the parent item: what
the operator sees, the contracts and schemas it changes, the change to the
architecture document (an architecture change goes into that document first,
where the target's rules say so), what is out of scope, and how it is proven. The owner approves
the design in the app. Nothing is split before that.

**2. Split.** The planner writes the parts as **child items**, each its own item
file and job ticket, linked to the parent (a `> **Part of** | <PARENT-ID> |`
line in the file; on GitHub the child issues are linked to the parent issue).
Each child says:
- the files it will change, and the children it depends on;
- its size (S or M; a child of size L is split again);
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
passes every test and breaks nothing for an operator when it is merged alone. No
on/off switch hides half a feature. So the planner orders the children so that what an operator sees
lands last, after what it needs.

**5. The version is the boundary.** All children of a feature are Must items in
the same version, so a release never ships half a feature: the Release button
stays off until every child is DONE. A feature too large for one version's limits
is split into two features, each whole on its own.

**6. Feature review.** When the last child merges, a reviewer reads the whole
feature against the approved design (the combined change, the operator manual,
the screenshots, the architecture document). Its findings become children of the
same parent. Then the parent is DONE.

**What the app shows:** a feature as one row with its children (done / total,
which wait on which), the design and the split as items in Your actions, and the
feature in the version it belongs to.

**Proof in the sandbox:** one feature of 4 children, one depending on another and
two on the same file; the design and split approved in the app; children built on
two work types at once; every merge leaves the sandbox's tests passing; the
release stays blocked until the last child and the feature review are done.

## 4b. Priority: the owner decides what goes first

Every approved item has a job ticket from intake on, so its priority is a label
on that ticket, which the owner sets in the app at intake or at any time:
`priority:top`, `priority:high`, `priority:normal` (the default), `priority:low`.
A feature's priority applies to all its parts.

Which ready item a builder takes next, in this order:
1. **Fixed first, always:** the fix for a red main, then security Highs.
   Priority cannot move anything above these.
2. **The owner's priority:** Top, then High, then Normal, then Low.
3. **Within one priority:** parts of a feature in the version being worked on;
   then items of the version being worked on and items with no version; then
   items of later versions; oldest first.
4. **A share for later versions:** a setting, default 1 builder slot, kept for
   items of later versions (features first), so a later feature is built and
   reviewed by the day its version starts. 0 turns it off.

Priority changes only the order of building. It never lets an item past a gate,
a merge in the wrong version, or a version limit. To ship something sooner, the
owner moves it into the version being worked on, and the version limits still
apply. Every change of priority shows in Activity with who made it.

## 5. The Factory coordinator

### The step table

| Job is at | When | It does |
|---|---|---|
| Ready | a builder of its work type has room | starts the builder → Building |
| Building | the branch is pushed and the builder has finished | starts the reviewer, and the security reviewer on a risky path → Review |
| Review | the verdict is SHIP | opens the pull request → CI |
| Review | the verdict is fix | back to the same builder with the findings, round + 1; after round 3 → Waits for the owner |
| CI | `CI result` passed on the head, main merged in | the guard checks, then merge → Merged |
| CI | `CI result` failed | back to the builder with the failing test |

Every step is safe to run again: the coordinator reads the state fresh each
time, and does not start a worker that is already running for a job.

### Merging

- A GitHub App made for the factory, installed on the target only, with write
  access to contents and pull requests. If its key is held by the factory, it is
  kept in Key Vault and never leaves it.
- The guard checks for the exact commit: `CI result` passed; the review said SHIP
  on that commit, with the security pass where needed and the layer-2 scan record
  where needed; main is merged in; nothing waits for the owner; the factory is
  not paused; main itself is green.
- The merge call carries that commit id. If anyone pushed after the checks,
  GitHub refuses the merge.
- One merge at a time; after each, main's CI must pass before the next.
- GitHub does not enforce branch rules on a personal private repository, so the
  guard is the only gate. That is why it is plain tested code with a mutation
  test for each refusal.
- If main fails after a merge, the factory stops merging, files the failure as
  the first job and tells the owner. A bad change is undone by a revert pull
  request, never by rewriting main.
- Which items may merge: only items of the version being worked on and items
  with no version (section 8), because a release is cut from main. Items of later
  versions are built and reviewed, then wait. Between the release security scan
  and the Release press, merging stops.
- Still the owner's decision: the factory merges by itself, or the owner presses
  merge for the first batch and it switches later.

### Where it runs: routines first, Azure Functions as fallback

From the Claude Code documentation, checked 2026-11-28
(https://code.claude.com/docs/en/routines.md,
https://code.claude.com/docs/en/cloud-environments.md):

| Need | Claude Code routines | Verdict |
|---|---|---|
| Wake on a label or a pull request | GitHub issue and pull request events, labels included | documented |
| Wake when CI finishes | no such trigger; the target's last CI job adds a label, and that wakes it | workaround, to prove |
| Backstop timer | once an hour at most | slow, fine as a backstop |
| Run the guard | runs the guard code in its own clone | yes |
| Merge | `gh pr` and `gh issue` are refused by the cloud proxy; a merge through the REST interface is not documented; merges carry the owner's GitHub user | unknown, to prove |
| Two events at once | each event starts its own run | needs a lock, to prove |
| Speed | each run clones the repository: minutes per step | acceptable |
| Limits | 100 runs an hour per account, 30 an hour per routine for API fires; GitHub event caps not published | measure on a real batch |
| Stability | research preview | may change |

Six probes decide (section 10). If all pass, the coordinator is routines. If any
fails, it is an Azure Functions app (Flex Consumption) in its own resource group:
GitHub webhooks for every label, pull request and finished CI run, a timer, and
merging with the GitHub App. Cost at the westus3 on-demand rate of $0.000037 per
GB-second (Azure retail price list, 2026-11-28): about $2.50 to $10 a month,
before storage and Key Vault. It needs the owner's go, and is deployed from the
owner's work PC by scripts.

Rejected as coordinator:
- A Claude Code GitHub Action: needs a runner, and CI runners are for CI only
  (design rule 3).
- A script on the PC with Windows Task Scheduler: rejected by the owner; the PC
  must not be needed.
- Claude Managed Agents alone: cannot receive GitHub events.

## 6. The decider

The judgement steps all have a fixed set of answers:

| Step | Answers |
|---|---|
| Intake | eligible / eligible, stops for the owner's layer-2 scan / not for the factory |
| Size | one job / a feature that needs a design (section 4a) |
| Version kind | patch / minor / major / none |
| Must or May | must / may |
| Routing, when rules tie | a work type |

- First choice: a Claude Code routine, "Factory intake decider", on the owner's
  Claude Ultra plan. The coordinator fires it with the item ID; the routine reads
  the item, writes its answer and a one-line reason to GitHub (a label and a
  comment) or "not sure", and that change wakes the coordinator. A "not sure"
  item waits for the owner.
- Fallback: the Claude API, paid from the Ultra plan's monthly API credit
  ($200 a month).
- Not used now: Microsoft-Decision-1.1 (probabilities for fixed answers). It is
  available in Microsoft Foundry, OpenRouter and Vercel, not through the owner's
  GitHub Copilot plan. It can be tried later in a Foundry resource, on the
  owner's go.
- Before it sorts a real item, the decider is measured against the target's done
  items whose outcome is known (release note section, version kind, layer-2
  scan).

## 7. Work types

One registry. Each entry: key, name, product, model, where it runs, what it can
do, its CI runners, its limit and the reason, what pays for it, on or off, and
three scripts (start, status, stop). To add a type: one entry and its scripts.
To stop one: turn it off; its new jobs go to the next type the rules allow, and
its current jobs finish.

| Work type | Product | Model | Runs on | CI runners | At once |
|---|---|---|---|---|---|
| Claude Code builder on the PC | Claude Code, the target's builder agent (the bootstrap adds a default) | Claude Opus 5.5 | The owner's PC, its own git worktree; pulls jobs while the PC is on | Fixed | Shared PC limit of 4 (each runs the full suite on the PC; at most 2 suites at once) |
| GitHub Copilot CLI builder on the PC (to be proven) | GitHub Copilot CLI | the model chosen in Copilot CLI (to be measured) | The owner's PC, its own git worktree; pulls jobs while the PC is on | Fixed | Shares the PC limit |
| GitHub Copilot coding agent | GitHub Copilot coding agent, started by assigning the issue | GPT-6.1 Sol | A GitHub Actions job on a GitHub-hosted Ubuntu runner | On-demand | One per issue |
| Claude cloud builder (to be proven) | A Claude Code routine (Ultra plan) or Claude Managed Agents (API credit) | Claude Opus 5.5 | Anthropic's cloud | On-demand | One per issue |
| Independent reviewer | the target's reviewer agent | Claude Opus | To be proven: a routine; otherwise Managed Agents, or the PC | - | One per item in review |
| Security reviewer | the target's security reviewer agent | Claude Opus | as the Independent reviewer | - | One per item in review on a risky path |
| Copilot code review at Max | GitHub Copilot code review, effort Max | several models together (Claude Opus 5.5, Claude Sonnet 5.5, GPT-6 Astra, GPT-6.1 Sol), about $10 each | A GitHub Actions job | - | One per pull request |

Only builders have a limit, and it has a reason. A reviewer only reads and never
runs the suite, so one starts for each item that reaches review.

**Reviews are the most doubtful part.** The routines documentation describes
tasks, not reviews. A review needs the target's rules (CLAUDE.md, AGENTS.md, the
review skills), the reviewer agent definition, the reviewer's memory of past traps
(not in the repository), and time to trace code (cloud commands stop at 10
minutes). The review bake-off (section 10) decides where reviewers run.

Routing (first match wins; a type that is off is skipped): a tool only the PC
has, a local suite run or a risky path → a PC builder that is on; size S or M with no
risky path → the Copilot coding agent, then the Claude cloud builder; anything
else → a PC builder. Jobs that only a PC builder can take wait while the PC is
off. How the two PC builders split work while both are on is decided when
Copilot CLI is proven. The owner can change the work type of one job in the app.

## 8. Versions

Every OPEN item has a target version, one line in its file:
`> **Version** | 1.1.2 |`. The decider proposes it with a reason; the owner
approves or changes it at intake. A done item needs no line: the app finds the
release tag that holds its merge ("Shipped in 1.1.0"; "Before 0.2.0" for items
closed before the first tag).

| Kind | When |
|---|---|
| Patch (1.1.x) | a security fix or a bug fix; no new step for the target's users; no change to stored records |
| Minor (1.x.0) | anything new the target's users see or do (a screen, a step, new scope), or a step after the update |
| Major (x.0.0) | drops support, needs a new install, or breaks stored records; never proposed, always the owner's decision |
| No version | release note "none" (CI, tests, the ledger, tools); ships with the next release and never holds one |

- When: a security High, or a defect that can reach a customer's machine, goes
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

## 9. Releases across two repositories

| Step | What happens | Who |
|---|---|---|
| 1 | `CI result` passed on the head of main | checked |
| 2 | Release security scan (Claude Security, medium) of last tag to main, record committed | the owner, in his own Claude Code session |
| 3 | No open code scanning alert in the public repository | checked |
| 4 | Every item closed since the last tag has its release note line | checked |
| 5 | Every Must item of the version is DONE | checked |
| 6 | Release workflow: checks CI, commits the version, runs the export check, tags | the owner presses it |
| 7 | Public release workflow: exports the tag, opens `release/<version>` in the public repository | starts by itself |
| 8 | Public CI on that pull request | runs by itself |
| 9 | Merge the public pull request | the owner |
| 10 | Public publish: waits for CI on the merge commit, makes the bill of materials, tags and publishes | runs by itself |

A target with one repository skips steps 3, 7, 8, 9 and 10; the settings file
says which. The Release button in the app cannot be pressed while a check
fails or is not known.

The per-target settings file holds what is special to a target: its risky paths,
when the security pass and the layer-2 scan are needed, the version limits, the
release workflows and the public repository.

## 10. Proving it: the sandbox

| Repository (all private) | Role |
|---|---|
| `software-factory` | the factory itself and its tests |
| `factory-sandbox` | a small practice project: a few PowerShell functions with Pester tests, a quick CI on GitHub-hosted runners (a minute or two a run), about 20 made-up items in the factory's item format, its own GitHub App and routines |
| `factory-sandbox-public` | plays the public repository, to prove a release across two repositories |
| `factory-sandbox-new` | an empty repository (made 2026-11-29 with the owner's approval), to prove the bootstrap into a new project |
| the first real target | not touched until cut-over |

Stages, each passing before the next:

0. **The bootstrap (section 13):** into `factory-sandbox` as an existing project (its own code, CI and items stay as they were; its CI still passes) and into `factory-sandbox-new` as a new project; a second run changes nothing; a run with only Claude Code, and one with only GitHub Copilot, each turn on the work types that tool has and no others. Every later stage runs on the sandbox the bootstrap made, so each flow proves the bootstrap too.
1. **Pieces (probes), each with a pass test:**
   - the GitHub App merges at a named commit, is refused when the head moved, and sets labels;
   - routines as coordinator: a label and a pull request event each wake it; the last CI job's label wakes it; it merges at a named commit and is refused when the head moved; two events at once do not both act on one job; the hourly run picks up a missed event; one version of 15 items stays inside the limits (all six pass, or the coordinator is the Function);
   - the coordinator fires the decider routine and the answer comes back through GitHub; the same through the Claude API;
   - a Claude cloud builder as a routine and through Managed Agents builds one item to a pull request; the cheaper one that works is used;
   - the review bake-off: the routine reviewer and the PC reviewer review the same branches (past branches with known findings, and branches with defects put in on purpose); pass only if the routine finds every MUST FIX the PC reviewer finds and invents none; otherwise reviews run on Managed Agents or stay a PC work type;
   - assigning an issue starts the Copilot coding agent;
   - Copilot CLI on the PC builds a job to a branch that passes the same review and CI;
   - the app reads GitHub and the coordinator health.
2. **Flows, end to end:** intake to merged; a feature of 4 children from design to feature review (section 4a); sent back by review; CI fails; 3 rounds then waits; main red stops merging; pause; two events at once; a day with the PC off; a version fills and overflows; a full release to `factory-sandbox-public`.
3. **The decider measured** on a read-only copy of a real repository's done items whose outcome is known.
4. **The app** pointed at the sandbox through its repository picker.
5. **Cut-over** to the first real target, chosen by the owner: the bootstrap puts the factory into it, then a first batch of 10.

Done when: the bootstrap put the factory into a new and an existing sandbox repository with no hand edits; 10 items go from intake to merged with every gate; the app was closed
and reopened mid-batch and every job carried on; with the PC off for a day, cloud
jobs still started, finished and merged; the batch merged more than it filed; the
owner was asked things only through Your actions; every OPEN item has a version
and none is past its limits; one release went through the Releases screen.

## 11. The Software Factory app

An artifact installed as a desktop app from the Claude desktop app. Window title:
"Software Factory · <repository>". It reads GitHub and the coordinator, writes the
owner's actions to GitHub (approve, decide, pause, set a version, send back), and
shows notifications.

Screens. Operate: Live view (every stage, each job where it is, return paths
drawn with counts, the stages that wait for the owner, side panel with Your
actions / Problems / Activity, one filter bar, arrange by stage or by where it
runs), Versions, Releases, Repository, Backlog, History, Trends. Set up: Work
types, Routing rules, Version rules, Compute, Connections (health of each sign-in
and token, the coordinator, the decider, the API credit, and the local tools),
Settings. Every opened part has Cancel or Close and Escape. Lists sort, filter and
page so hundreds of rows stay readable.

## 12. Still the owner's to decide

| Decision | Recommendation |
|---|---|
| Who presses merge | the factory, after the guard; or the owner for the first batch |
| The Azure Functions coordinator | only if a routine probe fails |
| First batch size | 10 items |
| Layer-2 scans for factory jobs that change a role, a permission, sign-in or the install | keep a scan on each such branch |

## 13. The bootstrap: putting the factory into a repository

The factory goes into any repository on GitHub, new or existing, with one
command from the factory repository:
`tools/Install-SfFactory.ps1 -Repository <owner>/<name>`. It is safe to run
again: it reads what is there, adds only what is missing, and never deletes or
rewrites the target's own files.

| Step | What it does |
|---|---|
| 1. Read | Reads the target: its default branch, its CI workflows, a backlog folder if one exists, the factory files if a run already put them there. A new project has none of these. |
| 2. Tools | Finds the tools the owner has: `gh` (required), Claude Code, GitHub Copilot CLI, the Copilot coding agent on the target, a Claude routine. Each work type whose product is missing is off in the target's registry. At least one builder must be on, or the bootstrap stops and says which tool is missing. |
| 3. Labels | Makes every factory label (section 4) that is missing, through the GitHub REST interface. It never deletes or renames a label. |
| 4. Files | Opens ONE pull request in the target, never a push to `main`, with: `.factory/settings.json` (schema `target-settings`, filled from what step 1 read and the defaults), `.factory/work-types.json` (schema `work-types`, from step 2), `docs/backlog/README.md` with the item format when the target has no backlog, the builder and reviewer agent definitions for the work types that are on, and a final CI job named `CI result` (section 10) added to the target's CI, or a small CI workflow when it has none. |
| 5. Your actions | Lists what only the owner can do for this target: install the Claude GitHub App, approve the routine's GitHub connection, merge the bootstrap pull request. Nothing starts until that pull request is merged. |

- **An existing backlog in another format** is not converted by the bootstrap.
  It is read as backlog items by intake: each becomes a job ticket at
  `factory:to-sort`, and the decider sorts it, as for any new item.
- **An existing CI** keeps its jobs; the bootstrap adds only the `CI result`
  job that needs them all. If the target's CI already has a job by that name,
  the bootstrap reads it and says whether it needs every other job.
- **Removal** is the reverse pull request and a label clean-up the owner
  approves; the target's own files are untouched.
- **What it never does:** push to `main`, store a secret, hold a private key,
  or start a worker. The coordinator starts work only after the bootstrap pull
  request is merged.
