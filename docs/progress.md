# Progress log

What the build session did, newest first. The owner reads this in the
morning. Each line: the item, and what happened. Each heading is a date in UTC.

## 2026-12-08

Pull requests 96 to 101 merged. Main is green after each merge.

- SF-TEST-RECORD-WRITER-1 merged on 2026-12-05 as PR 95, after the line
  below was written. The owner's Claude Security branch scans of the merge
  identity branch and the test record writer branch found 0 findings each.
- SF-PC-WORKER-PATH-1 (96): each PC worker folder has a short name of fixed
  length. A path that is too long posts no claim. When git refuses a clone,
  the report gives git's reason. Filed SF-PC-WORKER-FOLDER-MOVE-1.
- SF-PC-TOOL-SIGNIN-1 (97): before the claim, the PC command finds the
  tool's program and asks `claude` if it is signed in. A batch file, a
  missing program, signed out or Not known: no claim, so no lost round. The
  review took four rounds. Filed SF-PC-COPILOT-SIGNIN-1,
  SF-PC-TOOL-SIGNIN-SANDBOX-1 and SF-BOUNDARY-PROCESS-SCAN-1.
- SF-PC-WORKER-SANDBOX-1, the third run: one scheduled task on the PC,
  deleted after its run, started the builder on job ticket 11. The clone
  into the short folder worked. Claude Code then refused the builder's `gh`
  command, so nothing was pushed (SF-PC-BUILDER-GH-DENIED-1). The next run
  wrote the end record `failed`, as the design says. Nothing stays installed
  on the PC. PR 98 records the run.
- SF-PC-BUILDER-GH-DENIED-1, the probes (99): six probes ran the builder's
  `gh` read, also from a scheduled task on the PC. Each read ran. The cause
  of the refusal is not known. Filed SF-PC-WORKER-CLEAN-ENV-1.
- SF-PC-WORKER-CLEAN-ENV-1 (100): a PC worker and the sign-in read start
  without the variables of the Claude Code session that runs the PC command.
  The variables that sign the tool in stay. The review found two more
  session variables, and the branch removes them too. Filed
  SF-PC-WORKER-CLEAN-ENV-2.
- SF-PC-BUILDER-GH-DENIED-1, the report (101): the Claude Code builder
  writes its result as JSON. The PC command's report line names each
  command that Claude Code denied, and sends none to GitHub. A log that
  cannot be read gives Not known. The item stays open for the fourth
  sandbox run. Filed SF-PC-COPILOT-DENIALS-1. The analyzer stop happened
  twice more, and SF-RUNNER-STOP-1 records it.
- Next: the fourth sandbox run (SF-PC-BUILDER-GH-DENIED-1). It also
  measures the shape of a denial and SF-PC-WORKER-CLEAN-ENV-2.

## 2026-12-05

Pull requests 88 to 93 merged. Each item file holds what was built and how
it was checked.

- SF-RECORD-WRITE-1 (88): the reviewer and the security reviewer post their
  own records on the job ticket. The coordinator never posts a record.
- SF-WORKER-START-PC-1 (89): the PC command starts a builder on the PC from
  a fresh clone. The worker reads its task only from the start record that
  the coordinator wrote.
- The owner decided (90): a "no effect" change in a report of outside
  changes becomes a job that changes only the pin. The guard still checks it.
- SF-JOB-FACTS-1 (91): the labels for scope, complexity ("simple" or
  "complex", the owner's choice) and risk. Settings version 5.
- SF-PC-WORKER-SANDBOX-1 (92): two runs by hand in `factory-sandbox`. The
  first clone failed on a long path (SF-PC-WORKER-PATH-1). In the second, the
  claude sign-in on the PC had ended (SF-PC-TOOL-SIGNIN-1). The run is not
  done. No scheduled task was made.
- SF-MERGE-IDENTITY-BYPASS-1 (93): the design of a merge GitHub App that is
  the one bypass actor of the default branch. It protects nothing while a PC
  worker has the owner's admin rights, so SF-WORKER-ADMIN-TOKEN-1 comes
  first.
- SF-TEST-RECORD-WRITER-1: built and reviewed. The review found that the
  same admin rights problem applies, and a limit of 1000 in a GitHub list.
  The fix round is in its branch.
- New rules for agents: never let git open an editor, and never let a test
  open a window. Both happened today on the owner's PC.

## 2026-12-04

Pull requests 61 to 86 merged, from 2026-11-30 to 2026-12-04. Each item
file holds what was built and how it was checked. The chore pull requests
61, 66, 69, 73 and 74 have no item file.

- The owner decided the scope freeze (SF-SCOPE-FREEZE-1, 62): no new part
  until one job goes from item file to merge in the sandbox.
- Fixes on the seam: the readiness check reads who may bypass the branch
  rules (SF-READY-BYPASS-1, 63). A reviewer reads its rules from main
  (SF-REVIEWER-RULES-FROM-MAIN-1, 64). More files that steer an agent need
  the security pass (SF-RISKY-FLOOR-2, 65).
- SF-WORKTYPE-SCRIPTS-1 (67): the contract of the start, status and stop
  scripts, and their check. SF-PC-CHOICE-1 (68): a work type on the PC is a
  valid choice.
- The design: the three loops and the owner's role (SF-LOOPS-DESIGN-1, 71),
  new Claude features (SF-CLAUDE-NEW-FEATURES-1, 75), the job queue
  (SF-QUEUE-AGENT-1, 76), how the factory changes (SF-FACTORY-EVOLVE-1,
  77), and an AI agent that installs the factory (SF-AGENT-INSTALL-1, 80).
- The three items before the first end-to-end run are done:
  - SF-DONE-MEANS-1 (78): the status comment holds what "done" means.
  - SF-FAIL-BEFORE-PASS-AFTER-1 (81): the guard's test record check. It is
    off until the test record workflow and its GitHub App are in the install
    (SF-TEST-RECORD-WRITER-1 built the workflow's code; SF-TEST-RECORD-APP-1).
  - SF-GAMING-REVIEW-1 (85): the guard reads the gaming answer of the
    review. It is off until the settings file sets `gamingCheck` to true.
  - Your Claude Security scans of feat/sf-fail-before-pass-after-1 and
    feat/sf-gaming-review-1 found 0 vulnerabilities.
- SF-WORKER-START-CLOUD-1 (79, 82): the cloud worker start is built. In
  `factory-sandbox`, one coordinator run and one cloud worker run took job
  46 to a pushed branch. It is not proven end to end (SF-FLOWS-1).
- SF-CLOUD-TEST-TOOLS-1 (83): the cloud worker prompt gets Pester and
  PSScriptAnalyzer from two pinned files. The live cloud run is not done.
- SF-CI-TEST-TIMEOUT-1 (84): the tests job has a limit of 30 minutes, after
  two runs on main hit the old limit.
- The README: the cloud builder (70), the three loops (72), and one picture
  of the whole factory (SF-README-ONE-PICTURE-1, 86).

## 2026-11-30

Pull requests 40 to 60 merged. Each code change had an independent review,
and each risky one a security pass. Main's CI result passed after each set
of merges.

- The coordinator reads what each worker did (40), installs one pinned and
  checked PowerShell (41), and opens the job's pull request once (44).
- The control panel follows the approved mock-up with real data only (43).
- SF-VERDICT-SOURCE-1 (48): each role has its own identity in the design.
  When the factory merges by itself, the guard refuses a review from a
  builder's account. The owner's Claude Security scan found 0 findings.
- The Claude Security line names the branch, and scan folders are never
  committed (49).
- The public face, after the owner's review of the README:
  - SF-README-2 (50): a new README in the structure of the owner's other
    public repository, with pictures in light and dark.
  - SF-APP-DEMO-1 (52): `Start-SfApp -Demo` and `src/app/demo.html`, with
    example data only.
  - SF-USER-GUIDE-1 (53): a user guide with 19 screenshots from the demo.
  - SF-ARCHITECTURE-DOC-1 (56): what is built, with two pictures. A separate
    reviewer checked its facts against the code.
- SF-ROUTE-1 (51): a job at Ready gets its work type. A risky path, or any
  folder above one, goes to the PC builder. Three review rounds.
- SF-COORDINATOR-GUARD-1 (54): the coordinator asks the guard at CI, names
  the merge command, and can never merge. A gate test keeps merge calls out
  of the coordinator. Five review rounds turned it from a list of known
  tricks into an allow-list. Its header says that it is a static check, not
  a proof against hostile code; SF-GATE-LIMITS-1 lists what it does not see.
- SF-SECURITY-REVIEW-1 (55): an independent review of the whole factory on
  Fable 5.2 at x-high. It found 0 Critical, 3 High, 5 Medium and 7 Low
  findings. The report is in `docs/reviews/`. Every finding is in a work
  item. Its main advice: add no new parts until one job goes from item to
  merge in the sandbox.
- Fixes from that review:
  - SF-APP-STALL-1 (57): one stalled connection no longer blocks the control
    panel. The first CI run on Linux showed that the .NET listener answers a
    wrong Host with 404; the test now accepts that.
  - SF-READY-PROOF-1 (58): the readiness check reads the real branch rules.
    The merge command names who wrote each proof, and refuses a pull request
    from another branch or a fork.
  - SF-RISKY-FLOOR-1 (59): CLAUDE.md, AGENTS.md, CONTRIBUTING.md, `.claude`,
    `.github` and `.factory` always need the security pass.
  - SF-SECURITY-PASS-STALL-1 (60): a guard refusal that no run can clear
    makes the job wait for the owner, with the guard's reason.

- Merged from the architecture review (pull requests 30 to 38). Each had an
  independent review, and each risky one a security pass. Every review found
  real defects, and each defect was fixed with a test:
  - SF-INSTALL-NOVICE-1 (30): `-Tools claude|copilot|both`, a `not-built`
    proof value, a branch protection check, the bootstrap makes the control
    issue, `Test-SfFactoryReady`.
  - SF-APP-LOCAL-1 (31): `Start-SfApp`, the control panel on 127.0.0.1 with
    no Claude and no Azure. The review found a session key in a cookie that
    another program on the PC could read. It is now in a header.
  - SF-RETRY-1 (32): one place calls GitHub, and it repeats only safe calls.
  - SF-ACTIONS-HOST-1 (33): the coordinator in a GitHub Actions workflow. It
    ran live in `factory-sandbox`.
  - SF-PAUSE-WORKERS-1 and SF-READ-WAIT-1 (34): the pause stops new workers;
    a job with a failed read waits. Since SF-READ-WAIT-TIME-1 it goes on by
    itself when GitHub answers, and it shows in Problems after 2 hours.
  - SF-ACTIONS-BOOTSTRAP-1 and SF-TOOLS-COPILOT-1 (35): a Copilot-only team
    can install the factory. In `factory-sandbox-new` the GitHub Actions
    coordinator moved a job to Building with no Claude. The hourly run is off
    by default, and the factory copy comes only from a commit on main.
  - SF-COORDINATOR-EVENTS-1 and SF-CONFLICT-NO-CI-1 (36): a pull request
    steps only its own job; the lock is claimed only for a write.
  - SF-QUICK-START-1 (37): a README quick start for each kind of team.
  - SF-PRODUCT-NAMES-1 (38): "cloud scheduled task (formerly routine)" and
    "Copilot cloud agent (formerly Copilot coding agent)".
- In review: SF-STEP-INPUT-1, the coordinator reads what a worker did, so a
  job moves from Ready to CI by itself.
- Merged: SF-MERGE-COMMAND-1 (pull requests 25 and 26). In `factory-sandbox`
  the merge command merged job 35 at the commit the guard allowed, and
  refused job 37 after a later push. The sandbox run found a defect: a pull
  request that changed one file lost its version, so the guard refused it.
  Fixed with a test.
- Merged: SF-COORDINATOR-1 (pull request 28). Two review rounds found 6
  defects; all fixed with tests; 70 mutation checks caught. A mutation run
  hung for hours because a removed loop limit makes a test loop forever; the
  tests now stop at 1000 calls, and the writing-tests skill says so.
- The coordinator routine could not be made: the Claude GitHub App cannot
  read software-factory (owner action 11).
- The architecture review (SF-ARCH-REVIEW-1) ran on Fable 5.2 at x-high. Its
  findings are in `docs/reviews/2026-11-29-architecture-review.md`; nine
  decisions are in design section 14 (pull request 27); 20 items filed.
- Building from the review: the novice install (SF-INSTALL-NOVICE-1), the
  local control panel (SF-APP-LOCAL-1), the retry (SF-RETRY-1) and the GitHub
  Actions coordinator host (SF-ACTIONS-HOST-1).
- The merge call, choice A: you merged the allow rule in `factory-sandbox`.
  The merge probe routine then ran the exact allowed command. Claude's auto
  mode check still refused it, and GitHub got no request. Choice A does not
  work today. The build session builds the merge command (choice C,
  SF-MERGE-COMMAND-1) and removes the allow rule.
- Copilot: you approved the waiting runs on pull request 12 and switched off
  the approval setting. `CI result` passed on its head commit.
- SF-COORDINATOR-1: the independent review found 5 defects (a worker could
  start twice when GitHub lists a comment late, a closed job ticket got a
  builder, a late event could wait an hour, the control issue was stepped as
  a job, missing mutation results). The builder is fixing each with a test.
- The bootstrap ran into both sandboxes: `factory-sandbox` (an existing
  project: its own code and CI kept) and `factory-sandbox-new` (empty, after
  a README). A second run changed nothing; Claude-only and Copilot-only runs
  turned on only their own tools. Both bootstrap pull requests passed CI and
  merged.
- Merged: SF-STEP-TABLE-1 (the step table), SF-APP-1 first slice (the app
  reads a snapshot of the target; measured in a browser), SF-BOOTSTRAP-1,
  SF-MERGE-PROOF-1 (the guard checks the CI workflow itself; edited records
  do not count), SF-MERGE-PROOF-2 (the pause, release stop, version and
  layer-2 need have a home; your pause cannot be lifted by anyone else or by
  a routine).
- Proven on the sandbox: the label `factory:paused` on the control issue made
  the guard refuse with "The factory is paused."
- In progress: SF-COORDINATOR-1, the coordinator routine and its lock.
### Before that


- Stage 1 probes, all run in the sandbox:
  - The GitHub Copilot coding agent: assigning a job ticket starts it; it
    built an item in 3.5 minutes, and the work passed review. Its CI waits for
    a setting only you can change (docs/owner-actions.md).
  - GitHub Copilot CLI on this PC built an item in 11 minutes (12.83 AI
    credits); it passed review and CI and merged.
  - A Claude cloud builder (a routine) built an item to a pull request with
    the PC doing nothing; it passed CI, went back once from review for an
    untrue sentence, fixed it in a minute, and merged.
  - The decider: a routine and Copilot CLI both answered five items right on
    size and version kind, and both refused to propose a major version.
  - The review bake-off: a routine reviewer found all 12 planted defects the
    PC reviewer found, and invented none. It could not run the tests in the
    cloud.
  - Measured on the way: a routine run right after its instructions change
    can run the old ones, so job details live on GitHub, never in a routine;
    the cloud network refuses the PowerShell Gallery.
- Merged: SF-SETTINGS-1 (the settings file and the one risky-path check),
  SF-REGISTRY-1 (the work-type registry, the one place for role choices),
  SF-GUARD-1 (the guard: 137 tests, every refusal mutation-checked, security
  pass clean; your branch scan is in docs/owner-actions.md).
- In progress: SF-STEP-TABLE-1 (re-review), SF-BOOTSTRAP-1 (being built).
### Earlier on 2026-11-29


- SF-ROUTINE-PROBES-1, probes 4 and 5: two events at once acted once with a
  lock made of claim comments (a git reference lock is refused by the cloud
  proxy); an hourly run found work no event had reached. SF-COORDINATOR-1
  filed: the coordinator routine and its lock.
- SF-WORDS-1 merged (pull request 4). SF-SETTINGS-1 and SF-REGISTRY-1
  started.
- SF-ROUTINE-PROBES-1, probes 1 to 3 run in `factory-sandbox`:
  - A label and a pull request event each woke a routine in 7 to 12 seconds.
  - A label that a CI job adds woke it too, so "CI finished" can wake the
    coordinator.
  - GitHub merges at a named commit and refuses when the head moved.
  - A routine could not make the merge call: Claude's auto mode safety check
    refused it. Your decision is in docs/owner-actions.md.
  - A new routine got all of the account's connectors (mail, files) unless it
    asked for none. Every factory routine now asks for none.
- SF-GUARD-1 and SF-STEP-TABLE-1 started in parallel.
- SF-MODULE-1 merged (pull request 2): the module skeleton and the schema
  checker. Four reviews found 9 defects in the loader and the checker, all
  fixed with tests. 26 mutation checks: 25 caught, 1 with no effect.
- SF-SANDBOX-1 merged in `factory-sandbox` (its pull request 2): a practice
  module, a CI that ends in `CI result` (proven to fail when a test fails),
  and 21 work items. It is an ordinary project, so the bootstrap can be
  tested on it.
- SF-WORDS-1 in review: the factory names no target and no target's product,
  and the design says it works on any project with any tools and puts itself
  into a repository (the bootstrap). This followed your question about a word from
  another project in the rules.
- `factory-sandbox-new` made: an empty private repository for the bootstrap's
  new-project test.
- SF-SCAFFOLD-1 merged (pull request 1). The independent review found 3
  defects in the gates; all fixed with tests. 31 mutation checks, 31 caught.

## Next

- The owner decides on the reviewer's own GitHub App (owner action 11), the
  merge flow, and the delivery route (SF-DELIVERY-ROUTE-1).
- The test record workflow goes into the install with its GitHub App, and
  runs in the sandbox (SF-TEST-RECORD-WORKFLOW-1, SF-TEST-RECORD-APP-1,
  SF-TEST-RECORD-SANDBOX-1). SF-TEST-RECORD-WRITER-1 built its code.
- One job goes from item file to merge in the sandbox (SF-FLOWS-1).
- The open findings of the security review, by severity.