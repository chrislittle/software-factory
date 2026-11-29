# Software Factory: design

Status: agreed design, 2026-11-28; revised 2026-11-29 (the factory names no
target, any set of tools, and a bootstrap: design rule 10, section 3a and
section 13).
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
| Factory coordinator | Moves each job one step by a fixed table, starts workers, merges | First choice Claude Code routines; fallback an Azure Functions app, which needs no Claude (sections 3a and 5) |
| Guard | Tested code that refuses any move without its proof | With the coordinator |
| Decider | Answers the judgement questions (section 6) | A Claude Code routine, the Claude API, or GitHub Copilot CLI (section 3a) |
| Workers | Builders and reviewers, by work type (section 7) | Their own places (section 7) |
| CI runners | The runners the target's CI uses, named in its settings file | GitHub-hosted, or the target's own |
| Software Factory app | The control panel (section 11); a Claude desktop artifact in version 1 | The owner's PC |

## 3a. Roles and the tools that can fill them

Each role except the app and the layer-2 scan has more than one tool. The
registry (section 7) is the one place that says which tool fills each role
for a target (decided 2026-11-29, SF-ROLE-CHOICE-1). The bootstrap
(section 13) sets each choice to off when the owner does not have its tool.
Every choice is proven in the sandbox (section 10) before a real target uses
it. "To prove" means that no probe has measured that choice yet.

| Role | Choices | What version 1 proves |
|---|---|---|
| Coordinator | Claude Code routines; the Azure Functions app, which needs no Claude (section 5) | Routines, by six probes. If a probe fails, the Azure Functions app. |
| Decider | A Claude Code routine; the Claude API; GitHub Copilot CLI (section 6) | The routine and the Claude API first. Copilot CLI: to prove, in the decider probes. |
| Builders | The four builder work types of section 7 | As section 7 says for each |
| Reviewer | The Claude reviewer; Copilot code review, which reads only a pull request (section 5); a Copilot CLI reviewer | The Claude reviewer first. Copilot code review and the Copilot CLI reviewer: to prove, in the review bake-off. |
| Security reviewer (risky paths) | The Claude security reviewer; a Copilot CLI reviewer with the security-review skill | The Claude security reviewer. The Copilot CLI security reviewer: to prove, in the review bake-off. |
| Layer-2 scan (the owner's branch scan) | Claude Security | Only this choice. |
| Release security scan | Claude Security; the target's own code scanning (a setting) | Claude Security. Code scanning as the only scan: to prove. |
| App | A Claude desktop artifact (section 11) | Only this choice. The factory runs the same without the app (design rule 1). A viewer that needs no Claude is a later item (SF-APP-ANY-1). |

An owner with only GitHub Copilot has these limits in version 1:

- The coordinator is the Azure Functions app. Version 1 builds it only if a
  routine probe fails; otherwise, for this owner, it is to prove.
- The decider is Copilot CLI after its probe passes. Until then, every item
  at intake waits for the owner.
- The reviewers are Copilot code review and the Copilot CLI reviewer, after
  the review bake-off passes for them.
- The release security scan is the target's own code scanning, which is to
  prove as the only scan.
- No security reviewer and no layer-2 scan is proven without Claude. So a
  job on a risky path waits for the owner, and a job that needs a layer-2
  scan waits for the owner.
- The app needs Claude, so the owner works from GitHub until SF-APP-ANY-1 is
  done.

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
- The issue text names the item file by its path, `docs/backlog/<file>.md`.
  The merge proof reads the item's version from that file (section 8).

**The control issue** (SF-MERGE-PROOF-2). One issue for each target holds
the owner's switches as labels. Its number is `controlIssue` in the settings
file. It is not a job ticket. It can be the lock issue (section 5), but it
does not have to be: an Azure Functions coordinator has no lock issue.

- `factory:paused`: the owner paused the factory. The guard refuses every
  merge.
- `factory:release-stop`: merging stopped between the release security scan
  and the Release press (section 9).

Anybody with write access can set a label, so a label counts only when an
owner set it. The owners are the GitHub accounts in `owners` in the settings
file. The merge proof reads the issue's labels and every page of its issue
events, and gives for each label:

| The label is | The events say | The proof says |
|---|---|---|
| on the issue | an owner made the newest `labeled` event | true |
| on the issue | another account made the newest `labeled` event, or no `labeled` event | Not known |
| not on the issue | nobody removed it after an owner set it | false |
| not on the issue | another account removed it after an owner set it, and no owner's event came after | Not known |
| not on the issue | an owner set it, and no `unlabeled` event follows | Not known |
| either | a read failed, or `controlIssue` is null | Not known |

A label name compares with no case: a label an owner writes in capitals
still counts. A login compares with its case, as the trusted sources do. A
Not known pause or release stop makes the guard refuse, and the job waits
for the owner. To clear it, the owner sets the label again and removes it.
A label event counts as the owner's only when its login is in `owners` and
it has no `performed_via_github_app`: the owner made it directly, not
through a GitHub App (SF-OWNER-LABEL-APP-1, decided 2026-11-29). An event
with an owner's login made through a GitHub App counts as another account's.
Why: a Claude Code routine writes with the owner's login and
`performed_via_github_app: claude` (measured on comments, section 5). A
routine, or a model in it, must not lift the pause or the release stop. A
routine can still set a label; the proof then reads it as Not known, which
stops merges. Measured 2026-11-29 in `factory-sandbox` (issues 8 and 17):
every issue event carries the field, null for the owner's own label writes.
An event of the label with no such field is Not known. If the owner's app
later needs to set these labels through a GitHub App, the owner decides
again. The app and the
coordinator do not leave the control issue out of the job tickets yet
(SF-CONTROL-ISSUE-JOBS-1).
Measured 2026-11-29 in `factory-sandbox` (issue 8): a label set again while
it was on gave a second `labeled` event with no `unlabeled` event between.
The events of one second came in the order of their ids. The shape of an
`unlabeled` event is not measured yet (SF-MERGE-PROOF-SANDBOX-1).

## 4a. Features: a larger item split into parts

Most items are one job for one builder. A feature or a larger improvement is not:
it needs a design first, and then several parts that more than one builder can
build.

**Intake sorts the size.** The decider adds one more answer: one job / a feature
that needs a design. A feature item becomes a **parent** and does not go to a
builder.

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
   reviewed by the day its version starts. A value of 0 keeps no slot.

Priority changes only the order of building. It never lets an item past a gate,
a merge in the wrong version, or a version limit. To ship something sooner, the
owner moves it into the version being worked on, and the version limits still
apply. Every change of priority shows in Activity with who made it.

## 5. The Factory coordinator

### The step table

| Job is at | When | It does |
|---|---|---|
| Ready | a builder of its work type has room | starts the builder → Building |
| Building | the branch is pushed and the builder has finished | starts the reviewer, and the security reviewer on a risky path → Review. If a reviewer of the job reads only a pull request, the coordinator first opens the pull request as a draft. |
| Review | the verdict is SHIP | opens the pull request, or marks the draft ready → CI |
| Review | the verdict is fix | back to the same builder with the findings, round + 1; after round 3 → Waits for the owner |
| CI | `CI result` passed on the head, main merged in | the guard checks, then merge → Merged |
| CI | `CI result` failed | back to the builder with the failing test |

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
- The coordinator never starts a builder while any worker runs for the job.
- A run that does not hold the lock does nothing.

**Rounds.** A review fix adds a round. A CI failure keeps the round. A fix in
round 3 makes the job wait for the owner, and round 4 never starts. The
builder starts with every finding on the head commit: each fix verdict, then
the failed CI result.

**Waits for the owner.** `factory:needs-owner` is a flag beside the state
label, not a state. The job keeps its state. While the flag is set, the step
table moves nothing. A status comment that shows the wait is not written
again, so it keeps the reason the owner was asked for. If the comment does
not show the wait, the step table writes it with the reason of the owner
wait, or "The job waits for the owner." when there is none.

**The guard's answer.** An allow counts only for the head commit, in the same
run. A refusal of checks that the guard read makes the job wait. A refusal
with a check the guard could not read (notKnown), or with no head commit,
makes the job wait for the owner.

**The status comment** holds one fenced json block (schema `job-status`)
between `<!-- software-factory:job-status -->` and
`<!-- /software-factory:job-status -->`, under plain lines for the owner.
Nothing after the end marker is read: Claude Code adds a footer to each
comment it posts.

**A reviewer that reads only a pull request** (Copilot code review). This
whole path is to prove, in the review bake-off (section 10, stage 1):

- At Building → Review, the coordinator opens the job's pull request as a
  draft. The reviewer reads the draft.
- The verdict is the reviewer's own words, mapped by a fixed rule. The
  review-rules skill gives every reviewer one report shape, which starts with
  `Verdict: SHIP` or `Verdict: FIX FIRST`. The rule reads only that line.
- A review with no verdict line, or with any other words, has no verdict.
  The job waits for the owner. The coordinator never reads "no must-fix
  comment" as SHIP.
- The verdict counts only for the head commit the reviewer read. A push after
  it makes the verdict old, and the guard refuses it (Merging, below).

### Merging

- A GitHub App made for the factory, installed on the target only, with write
  access to contents and pull requests. If its key is held by the factory, it is
  kept in Key Vault and never leaves it.
- The guard checks for the exact commit: `CI result` passed; the review said SHIP
  on that commit, with the security pass where needed and the layer-2 scan record
  where needed; main is merged in; nothing waits for the owner; the factory is
  not paused; main itself is green.
- The guard reads one document, the merge proof (`schemas/merge-proof.schema.json`),
  which the coordinator writes fresh from GitHub, and the target's settings
  file. A proof the coordinator could not read is null in that document, and
  the guard refuses it as Not known. What is risky comes from the settings
  file through the factory's one classifier, for each changed path and the old
  path of each renamed file. A review, security pass or scan record counts
  only from a trusted source of the settings file (its kind, login and GitHub
  App).
- The guard counts a `CI result` run only when GitHub Actions made it (the
  check run's GitHub App is `github-actions`) in the CI workflow. The CI
  workflow is the one workflow file on main, at `mainHeadCommit`, that has a
  job named `CI result`. A branch that adds a workflow with its own `CI result`
  job does not add a run that counts. A `CI result` run from any other GitHub
  App does not count. Every workflow run of the CI workflow on the commit must
  also be completed with success: a step can make a check run named
  `CI result` through the Checks API with the workflow's own token, so the
  check run alone is not proof. Whether such a check run joins the workflow
  run's check suite is not measured (SF-CI-CHECKRUN-PROBE-1).
- The guard also reads the `CI result` job of the CI workflow as the head
  commit holds it. It refuses the merge when that job does not need every
  other job of the workflow, or has no `if: always()`. A job added to the CI
  after the bootstrap then cannot fail outside `CI result`
  (SF-CI-RESULT-NEEDS-1).
- The guard runs again on the pull request's head at the moment of the merge
  call, whoever makes it. It never reuses an earlier decision.
- The merge call carries that commit id. If anyone pushed after the checks,
  GitHub refuses the merge.
- One merge at a time; after each, main's CI must pass before the next.
- The guard is the gate, whatever branch rules the target's GitHub plan
  enforces. Whether a plan enforces branch rules on a private repository is
  not verified. The guard is plain tested code with a mutation test for each
  refusal.
- If main fails after a merge, the factory stops merging, files the failure as
  the first job and tells the owner. A bad change is undone by a revert pull
  request, never by rewriting main.
- Which items may merge: only items of the version being worked on and items
  with no version (section 8), because a release is cut from main. Items of later
  versions are built and reviewed, then wait. Between the release security scan
  and the Release press, merging stops.
- Still the owner's decision: the factory merges by itself, or the owner presses
  merge for the first batch and it switches later.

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
- Every check run named `CI result` on the head commit, and on
  `mainHeadCommit`, goes into the proof with its GitHub App and the workflow
  file of its run. The guard counts them (above). The workflow files on main
  give the CI workflow; the same file at the head commit gives the `CI result`
  job.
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
  commit. This form is the first one; SF-SCAN-RECORD-1 and
  SF-VERDICT-SOURCE-1 decide the final record and its source.
- The pause (`factoryPaused`) and the release stop
  (`mergingStoppedForRelease`) come from the labels of the control issue and
  their issue events (section 4, The control issue). The owner sets them.
- The version comes from the item file that the job ticket's text names,
  read from main at `mainHeadCommit`, and from `versionInWork` in main's
  settings (section 8). The pull request must add or change that file. An issue text that names no item file, or two, is
  Not known. An item file that main does not hold is Not known.
- `layer2ScanNeeded` is a rule, not a decider answer (SF-MERGE-PROOF-2): it is
  true when a changed path, or the old path of a renamed file, is on a
  `layer2ScanPaths` pattern of main's settings (`Test-SfRiskyPath
  -Layer2Scan`). With no settings, or no list of changed files, it is null.

### Where it runs: routines first, Azure Functions as fallback

From the Claude Code documentation, checked 2026-11-28
(https://code.claude.com/docs/en/routines.md,
https://code.claude.com/docs/en/cloud-environments.md), and the probes in
`factory-sandbox` on 2026-11-29 (SF-ROUTINE-PROBES-1 holds each measurement):

| Need | Claude Code routines | Verdict |
|---|---|---|
| Wake on a label or a pull request | an issue or pull request event starts a run in 7 to 12 seconds; the event names the issue or pull request, not the label | measured: works |
| Wake when CI finishes | no such trigger; the target's last CI job adds a label with its job token, and that label event wakes the routine in about 12 seconds | measured: works |
| Backstop timer | once an hour at most; an hourly run found a labelled issue that no event had reached | measured: works |
| Run the guard | runs the guard code in its own clone | yes |
| GitHub writes | `gh issue create` was refused with "GitHub GraphQL is not available from Claude Code sessions" (first probe, 2026-11-29); the REST interface (`gh api`) wrote issues and comments; a label write from a routine is not measured yet; the cloud proxy refuses writes to git references (HTTP 403); comments carry the owner's GitHub user, with `performed_via_github_app: claude` | measured, except labels |
| Merge | GitHub merges at a named commit and refuses when the head moved (HTTP 409); but the routine's auto mode safety check refused the merge call before it reached GitHub | measured: blocked by default; the owner's decision (below) |
| Two events at once | each event starts its own run, and runs overlap; in one trial of two runs, a lock made of claim comments let exactly one act | measured once; proven under load in SF-FLOWS-1 |
| Speed | each run clones the repository: about 20 seconds for a small step | measured |
| Limits | 100 runs an hour per account, 30 an hour per routine for API fires; GitHub event caps not published; every label the coordinator writes is itself an event | measure on the first batch (SF-FLOWS-1) |
| Connectors | a routine made with no connector list gets every connector of the account | measured: the factory makes every routine with none |
| Stability | research preview | may change |

**The lock.** One lock issue for each target (its number is in the settings
file). A run that acts on job N posts `claim job N token <random>`, waits 10
seconds and reads every page of the lock issue's comments. It counts only
comments the coordinator wrote (the coordinator's account and
`performed_via_github_app`): on a public repository anybody can comment. After
the last `release job N`, the claim with the lowest comment id wins, and every
other run does nothing for job N. The winner reads the job again and runs
the step table until it answers "wait", at most a fixed number of steps in
one run, then posts `release job N`, so an event that arrives while it holds
the lock is not lost. A step that fails stops the run, and the job waits for
the owner.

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

**Who makes the merge call.** A routine cannot, with default settings: its auto
mode safety check refused the call. Changing a Claude safety setting is the
owner's decision (docs/owner-actions.md). Whoever makes the call, the merge
path is the same: the guard runs again on the pull request's head at that
moment, and the merge call carries the commit id the guard allowed, so GitHub
refuses it if anyone pushed after the check. Until the owner decides, a job
the guard allows stays at `factory:ci` and its status comment says it waits
for the merge call. The ways the owner can choose:

- allow the one merge call in the coordinator routine's settings, so the
  routine makes it. Measured 2026-11-29: a narrow `permissions.allow` rule in
  the target's `.claude/settings.json` did not stop the refusal, and claude.ai
  has no documented control for it, so this way does not work today;
- the Azure Functions app makes it with the factory's GitHub App;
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
  `not-decided`. When the coordinator routine or the Azure Functions app
  makes the merge call, it refuses: two parts would merge one job.
- It reads the job fresh from GitHub with the merge proof reads, and runs the
  guard on the pull request's head. The job ticket must be at CI.
- On the guard's allow, it makes the merge call with that commit id. If a
  commit came after the check, GitHub refuses (HTTP 409) and nothing changes.
  On a refusal of the guard, it prints each reason and merges nothing.
- After the merge call, it adds `factory:merged`, then removes `factory:ci`,
  then writes the coordinator's status comment, in that order. Everything it
  writes after the merge is built before the merge call: if the status
  comment cannot be built, it does not merge.
- If the job ticket has no status comment from the coordinator, it writes
  none: the app reads only the coordinator's, and the coordinator's
  record-merge step writes it on its next run.
- It is safe to run again. A run that finds the pull request merged makes no
  merge call. It finishes the labels and the status comment only when the
  head commit has a SHIP review and a passed `CI result`.
- A merge call with no answer from GitHub is Not known: the merge can have
  happened, so the next run reads the pull request before it acts.
- The merge call is the factory's one PUT, in
  `src/SoftwareFactory/Private/external/MergeCommandGitHub.ps1`. The general
  REST call has no PUT.
- It does not take the coordinator's lock yet (SF-MERGE-COMMAND-LOCK-1).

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
| Intake | eligible / not for the factory |
| Size | one job / a feature that needs a design (section 4a) |
| Version kind | patch / minor / major / none |
| Must or May | must / may |
| Routing, when rules tie | a work type |

- Whether a job needs the owner's layer-2 scan is a rule, not a decider
  answer: a changed path on a `layer2ScanPaths` pattern of the settings file
  needs it (section 5, How the coordinator builds the merge proof;
  SF-MERGE-PROOF-2).
- First choice: a Claude Code routine, "Factory intake decider", on the
  owner's Claude plan. The coordinator fires it with the item ID; the routine
  reads the item, writes its answer and a one-line reason to GitHub (a label
  and a comment) or "not sure", and that change wakes the coordinator. A "not
  sure" item waits for the owner.
- Second choice: the Claude API, paid from the plan's monthly API credit. On
  the owner's current plan, the credit is $200 a month.
- Third choice, to prove: GitHub Copilot CLI, for an owner with no Claude. It
  writes its answer to GitHub the same way. Where it runs, and whether its
  answers stay inside the fixed set, are for its probe (section 10, stage 1).
- Not used now: Microsoft-Decision-1.1 (probabilities for fixed answers). It is
  available in Microsoft Foundry, OpenRouter and Vercel, not through the owner's
  GitHub Copilot plan. It can be tried later in a Foundry resource, on the
  owner's go.
- Before it sorts a real item, the decider is measured against the target's done
  items whose outcome is known (release note section, version kind).

## 7. Work types

One registry. Each entry: key, name, product, model, where it runs, what it can
do, its CI runners, its limit and the reason, what pays for it, on or off, and
three scripts (start, status, stop). Each entry also names the roles it fills
(section 3a) and says whether it is proven or to prove. A builder entry also
says what jobs it can take and its place in the routing order. The registry
is `.factory/work-types.json` in the target (schema `work-types`). To add a
type: one entry and its scripts. To stop one: set it to off; its new jobs go
to the next type the rules allow, and its current jobs finish.

Each entry names the CI runners its jobs use. The names come from the target's
CI runners in its settings file (section 9), not from the factory.

| Work type | Product | Model | Runs on | At once |
|---|---|---|---|---|
| Claude Code builder on the PC | Claude Code, the target's builder agent (the bootstrap adds a default) | Claude Opus 5.5 | The owner's PC, its own git worktree; pulls jobs while the PC is on | Shared PC limit of 4. Each runs the full suite on the PC. At most 2 suites run at once. |
| GitHub Copilot CLI builder on the PC (to be proven) | GitHub Copilot CLI | the model chosen in Copilot CLI (to be measured) | The owner's PC, its own git worktree; pulls jobs while the PC is on | Shares the PC limit |
| GitHub Copilot coding agent | GitHub Copilot coding agent, started by assigning the issue | GPT-6.1 Sol | A GitHub Actions job on a GitHub-hosted Ubuntu runner | One per issue |
| Claude cloud builder (to be proven) | A Claude Code routine (the owner's Claude plan) or Claude Managed Agents (API credit) | Claude Opus 5.5 | Anthropic's cloud | One per issue |
| Independent reviewer | the target's reviewer agent | Claude Opus | To be proven: a routine; otherwise Managed Agents, or the PC | One per item in review |
| Security reviewer | the target's security reviewer agent | Claude Opus | as the Independent reviewer | One per item in review on a risky path |
| Copilot code review at Max (to be proven as a reviewer) | GitHub Copilot code review, effort Max | several models together (Claude Opus 5.5, Claude Sonnet 5.5, GPT-6 Astra, GPT-6.1 Sol), about $10 each | A GitHub Actions job | One per pull request |
| Copilot CLI reviewer (to be proven) | GitHub Copilot CLI, with the target's reviewer agent | the model chosen in Copilot CLI (to be measured) | To be proven, in the review bake-off | One per item in review |

Only builders have a limit, and it has a reason. A reviewer only reads and never
runs the suite, so one starts for each item that reaches review.

**Reviews are the most doubtful part.** The routines documentation describes
tasks, not reviews. A review needs the target's rules (CLAUDE.md, AGENTS.md, the
review skills), the reviewer agent definition, the review-traps skill (in the
repository, design rule 4), and time to trace code (cloud commands stop at 10
minutes). The review bake-off (section 10) decides where reviewers run, and
which reviewer tools find what the Claude reviewer on the PC finds.

Routing (first match wins; a type that is off is skipped): a tool only the PC
has, a local suite run or a risky path → a PC builder that is on; size S or M with no
risky path → the Copilot coding agent, then the Claude cloud builder; anything
else → a PC builder. These rules come from the entries' data: the first
builder in the routing order that is on and can take the job gets it. A type
that is to prove is skipped, unless the owner set it on knowingly. If no
usable type can take a job and one that can needs the owner's acceptance, the
job waits for the owner. If each one only needs to be set on, the job waits
until one is. If the
chosen type is at its limit, the job waits and does not go to a later type.
The running jobs of a type that is off still count against its limit. Jobs
that only a PC builder can take wait while the PC is
off. How the two PC builders split work while both are on is decided when
Copilot CLI is proven. The owner can change the work type of one job in the app.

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
- who makes the merge call: not decided, the coordinator routine, the Azure
  Functions app, or the owner's merge command (section 5);
- the spend limits (CLAUDE.md hard rule 7);
- the trusted sources: the GitHub login and GitHub App of each account whose
  comments count as the coordinator, the reviewer, the security reviewer and
  the layer-2 scan record (section 5). A comment from any other account
  counts for nothing;
- the lock issue of the coordinator routine: one issue for each target, which
  holds the claim comments of the lock (section 5);
- the Azure region of the Azure Functions app, when the coordinator or the
  merge call uses it (section 5);
- the owners: the GitHub accounts whose labels on the control issue count
  (section 4, The control issue);
- the control issue: the issue whose labels pause the factory and stop
  merging for a release, or null until the owner names one (section 4);
- the version in work, x.y.z, or null when no version is in work (section 8).

Which tool fills each role is not in this file. The work-type registry holds
each role choice (section 7). The reader does not know the coordinator, so a
separate check reads the registry's coordinator choice with this file. The
coordinator routine needs the lock issue. The Azure Functions app needs the
Azure region.

A path pattern names a file or a folder from the root of the repository, with
/ between folders. A pattern with no `*` and no `?` matches that path and
every path under it. The reader refuses a pattern that cannot match a path,
and says how to write one. One function answers "is this path risky" for the
whole factory, from this file.

The reader fills a default only where this document names one:

- the version limits (section 8);
- a builder share of 1 (section 4b);
- one repository with no later release steps (above);
- the merge call: not decided (section 5).

Every other setting is required. For those settings, the default of design
rule 10 comes from the bootstrap: it reads the target or asks the owner
(section 13), and writes the value into the file. The reader refuses a file
with a schema version it does not know, or with a required setting missing.
It names each reason. A refused file is not known, so the jobs of that
target wait for the owner.

## 10. Proving it: the sandbox

| Repository (all private) | Role |
|---|---|
| `software-factory` | the factory itself and its tests |
| `factory-sandbox` | a small practice project: a few PowerShell functions with Pester tests, a quick CI on GitHub-hosted runners (a minute or two a run), about 20 made-up items in the factory's item format, its own GitHub App and routines |
| `factory-sandbox-public` | plays the public repository, to prove a release across two repositories |
| `factory-sandbox-new` | an empty repository (made 2026-11-29 with the owner's approval), to prove the bootstrap into a new project |
| the first real target | not touched until cut-over |

Stages, each passing before the next:

0. **The bootstrap (section 13):** into `factory-sandbox` as an existing project (its own code, CI and items stay as they were; its CI still passes) and into `factory-sandbox-new` as a new project; a second run changes nothing; a run with only Claude Code, and one with only GitHub Copilot, each set on only the work types that tool has, and each has a tool for every role (section 3a) or stops and names the role that has none. Every later stage runs on the sandbox the bootstrap made, so each flow proves the bootstrap too.
1. **Pieces (probes), each with a pass test:**
   - the GitHub App merges at a named commit, is refused when the head moved, and sets labels;
   - routines as coordinator: a label and a pull request event each wake it; the last CI job's label wakes it; it merges at a named commit and is refused when the head moved; two events at once do not both act on one job; the hourly run picks up a missed event; one version of 15 items stays inside the limits (all six pass, or the coordinator is the Function);
   - the coordinator fires the decider routine and the answer comes back through GitHub; the same through the Claude API; the same through GitHub Copilot CLI (to prove: where it runs, and that its answers stay inside the fixed set);
   - a Claude cloud builder as a routine and through Managed Agents builds one item to a pull request; the cheaper one that works is used;
   - the review bake-off: the routine reviewer and the PC reviewer review the same branches (past branches with known findings, and branches with defects put in on purpose); pass only if the routine finds every MUST FIX the PC reviewer finds and invents none; otherwise reviews run on Managed Agents or stay a PC work type; Copilot code review and a Copilot CLI reviewer review the same branches against the same pass rule, and each one that passes becomes a reviewer choice for an owner with no Claude (section 3a); Copilot code review is proven on a draft pull request, with its `Verdict:` line mapped by the fixed rule of section 5; a Copilot CLI reviewer with the security-review skill is tried as the security reviewer;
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

In version 1 the app is a Claude desktop artifact, so it needs Claude. The
factory runs the same without it (design rule 1): the owner can act on GitHub
directly. A viewer that needs no Claude is a later item (SF-APP-ANY-1).

**How the app reads (SF-APP-1).** The app reads through one data interface
in `src/app/external/`, and the rest of the app is plain functions. The
interface has two sources:

- The snapshot source reads a snapshot file (schema `app-snapshot`). The
  tool `tools/Export-SfAppSnapshot.ps1` reads the target with `gh` and writes
  it. A snapshot shows GitHub at its read time, and Connections shows the time
  of each read.
- The live source reads GitHub itself. How an installed artifact reads GitHub
  is to prove (SF-APP-PROBE-1). Until then, the live source shows Not known.

The first slice writes nothing. The owner's actions come in SF-APP-ACTIONS-1.

In the Live view, the app reads the labels by the step table's own rule. One
fixture holds both readers to it (`tests/fixtures/job-labels.json`):

- Every `factory:` label except `factory:needs-owner` is a state label. A job
  with no state label, two, or one the step table does not know is in a Not
  known column.
- The round comes from the one `round:<n>` label, from 1 to 3. With no round
  label, the round is 1 at To sort, Ready, Merged and Stopped. At any other
  stage, or with another round label, the job is Not known.
- A job that waits for the owner stays at its stage, and the app marks it
  (section 5).

The coordinator's health in Connections is the time of the newest status
comment. A record of the coordinator's own runs is SF-COORDINATOR-HEARTBEAT-1.

Screens. Operate: Live view (every stage, each job where it is, return paths
drawn with counts, the stages that wait for the owner, side panel with Your
actions / Problems / Activity, one filter bar, arrange by stage or by where it
runs), Versions, Releases, Repository, Backlog, History, Trends. Set up: Work
types, Routing rules, Version rules, Compute, Connections (health of each sign-in
and token, the coordinator, the decider, the API credit, and the local tools),
Settings. Every opened part has Cancel or Close and Escape. Lists sort, filter and
page so hundreds of rows stay readable.

### The local server: Start-SfApp (SF-APP-LOCAL-1)

The artifact needs a Claude account. `Start-SfApp`, in the SoftwareFactory
module, serves the same page from the owner's PC. It needs no Azure, no
Claude account and no page on the web. It needs PowerShell 7, the module, and
`gh` signed in as the owner. So it works for an owner with only Claude and
for an owner with only GitHub Copilot.

`Start-SfApp -Repository <owner>/<name> [-Port <n>] [-Minutes 60]`:

- It listens on `http://127.0.0.1:<port>/` only. It never listens on all
  addresses, or on a name such as `localhost` that can resolve to another
  address. With no `-Port`, it takes a free port that the system gives.
- At each start it makes a new random session token (32 bytes). The token is
  good only while that run lasts. It prints one address:
  `http://127.0.0.1:<port>/?session=<token>`.
- A request with the right token in the address gets a cookie (HttpOnly,
  SameSite=Strict, Path=/) and a redirect to `/`. The token then leaves the
  address bar. The cookie name holds the port, so two runs do not mix.
- Every other request needs that cookie. A request with no token, or a wrong
  one, gets HTTP 403.
- The Host header must be exactly `127.0.0.1:<port>`. Another Host gets HTTP
  403. This stops a web page that points its own name at 127.0.0.1.
- An Origin header, when a request has one, must be exactly
  `http://127.0.0.1:<port>`. A POST must have one. Another origin gets HTTP 403.
- It sends no CORS header, so a page from another origin cannot read an answer.
- It serves a fixed list of files of `src/app`: the page and
  `external/data.js`. Any other path gets HTTP 404. No path can reach another
  file.
- It stops after `-Minutes` (default 60, at most 480), and on Ctrl+C. It runs
  in the owner's PowerShell window and leaves no process behind.

**Reads.** `GET /api/snapshot` builds the app snapshot (schema `app-snapshot`)
fresh from GitHub, with the same reads and the same code as
`tools/Export-SfAppSnapshot.ps1`. The reads live in
`src/SoftwareFactory/Private/external/` (CLAUDE.md hard rule 2). `gh` holds
the owner's GitHub sign-in, and the page never gets a token. When
`Start-SfApp` serves the page, the page reads this source. Otherwise it reads
the snapshot file, as before. The page shows the source it reads, and Not
known for a read that failed.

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

A write through `gh` uses the owner's own GitHub account, with no GitHub App.
So it counts as the owner's (section 4, The control issue). Measured
2026-11-29 in `factory-sandbox` (control issue 27): Start-SfApp added and
then removed `factory:paused` from a browser. Both issue events had the
owner's login and `performed_via_github_app` null, and the merge proof's
rule read the pause as on, then off.

**Why a token, and the Host and Origin checks.** Any web page in the owner's
browser can send a request to 127.0.0.1. The token, the Host check and the
Origin check stop a page from another site from reading or writing through
the server. A program that runs as the owner on the PC can already use `gh`
as the owner, so the server does not defend against such a program.

## 12. Still the owner's to decide

| Decision | Recommendation |
|---|---|
| Who presses merge | the factory, after the guard; or the owner for the first batch |
| Who makes the merge call (section 5) | the owner's merge command (SF-MERGE-COMMAND-1) until the owner chooses the Azure Functions app; the routine way was measured not to work (2026-11-29) |
| The Azure Functions coordinator | only if a routine probe fails |
| First batch size | 10 items |
| Layer-2 scans for factory jobs that change a role, a permission, sign-in or the install | keep a scan on each such branch |

## 13. The bootstrap: putting the factory into a repository

The factory goes into any repository on GitHub, new or existing, with one
command from the factory repository:
`tools/Install-SfFactory.ps1 -Repository <owner>/<name>`. It is safe to run
again: it reads what is there, adds only what is missing, and never deletes or
rewrites the target's own files.

The steps:

1. **Read.** The bootstrap reads the target: its default branch, its CI
   workflows, a backlog if one exists (a folder of files or a set of issues),
   and the factory files if a run already put them there. A new project has
   none of these. A repository with no commit stops the bootstrap: a pull
   request needs a commit on the default branch, so the owner makes a first
   commit and runs it again.
2. **Tools.** The bootstrap reads the tools on the PC it runs on: `gh`
   (required), Claude Code and GitHub Copilot CLI. It asks GitHub whether the
   target has the Copilot coding agent, and whether a Claude routine can reach
   the target. It reads the Copilot coding agent from the target's assignees
   list; that this read is right is to prove (SF-BOOTSTRAP-1). Whether a
   routine can reach the target is not read yet (SF-BOOTSTRAP-ROUTINE-1).
3. **Roles.** Each work type whose product is missing is off in the target's
   registry. The PC that runs the bootstrap is not always the builder PC, so
   the owner confirms the PC work types in Your actions. Every role must have
   at least one choice that is on: the coordinator, the decider, a builder, a
   reviewer and the release security scan (section 3a). If a role has none,
   the bootstrap stops and names that role and the tools that can fill it.
   A "to prove" choice does not count as on until its probe passed. The owner
   can set one on knowingly; the bootstrap then says that it is unproven.
   A missing security reviewer or layer-2 scan does not stop the bootstrap:
   each job that needs one waits for the owner (section 3a). The owner
   accepts a "to prove" choice with a parameter of the command
   (`-AcceptUnproven <key>`), never at a keyboard prompt. A choice whose
   product is missing stays off, even when the owner accepts it.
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
   - a final CI job named `CI result` that needs every other job (section 5,
     and the factory's AGENTS.md section 3), added to the target's CI, or a
     small CI workflow when the target has none. When more than one workflow
     runs on pull requests, or a workflow cannot be read, the bootstrap
     changes no workflow and says so in Your actions. The bootstrap stops,
     as Not known, where an added `CI result` job would fail on every pull
     request or not run on some: a job with its own `if:` condition, a
     `pull_request` trigger with a branch, path or type filter, or a working
     directory in the workflow's top-level defaults. It names each one, and
     the owner adds the job by hand or changes the workflow. A job added
     later is the guard's to check (SF-CI-RESULT-NEEDS-1).

   The pull request comes from one new branch, `factory/bootstrap`, with one
   commit. While that pull request is open, or that branch is there, the
   bootstrap opens no second one.
6. **Your actions.** The bootstrap lists what only the owner can do for this
   target:
   - Make or install the factory's GitHub App on the target (section 5). The
     bootstrap prints the exact steps and the permissions section 5 needs:
     write access to contents and pull requests. Whether setting labels on
     issues also needs write access to issues is to prove: the App probe
     (section 10, stage 1) measures it. Merging waits until the App is
     installed.
   - When a Claude choice is on: install the Claude GitHub App, and approve
     the routine's connection to GitHub. The Claude Code documentation
     (https://code.claude.com/docs/en/github-actions, read 2026-11-28)
     installs the App with `/install-github-app` in Claude Code, or at
     https://github.com/apps/claude. That these steps are enough for a
     routine is to prove (SF-BOOTSTRAP-1).
   - Confirm the PC work types (step 3).
   - Name the control issue (section 4) and the version in work (section 8)
     in the settings file. A new settings file names the account `gh` runs
     as as the one owner, and gives null for both. Until the control issue is
     named, the guard refuses every merge as Not known.
   - Approve the import of an existing backlog, if one is listed (below).
   - Merge the bootstrap pull request. Nothing starts until it is merged.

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
bootstrap reads it and says whether it needs every other job.

**Removal** is the reverse pull request, and the removal of the factory
labels. The owner approves both. The target's own files stay as they are.

**What it never does:** push to `main`, store a secret, hold a private key,
or start a worker. The coordinator starts work only after the bootstrap pull
request is merged.
