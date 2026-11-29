# Progress log

What the build session did, newest first. The owner reads this in the
morning. Each line: the item, and what happened. Each heading is a date in UTC.

## 2026-11-29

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
    a failed read waits up to 3 runs before it asks you.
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

- SF-STEP-TABLE-1 merges; SF-BOOTSTRAP-1 is reviewed, then run into
  `factory-sandbox` (an existing project) and `factory-sandbox-new` (empty).
- SF-COORDINATOR-1: the coordinator routine with the comment lock.
- Stage 2: the end-to-end flows on the bootstrapped sandbox.