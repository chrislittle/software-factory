# SF-FIRST-RUN-LIST-1: one ranked list says which items the first end-to-end run needs, and nothing else is built first

**DONE 2026-12-16.** PR: docs/sf-first-run-list-1-ranked-list. Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 1). Kind: plan and docs.

> **Open board** | Closed since this list was last checked | 1 | **SF-FIRST-RUN-LIST-1** | 2026-12-16. **One ranked list of 20 items says what the first end-to-end run needs, on the GitHub Actions coordinator** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1) found that no job
has gone from a job ticket to a merge on any host. The scope freeze of
design section 14.10 did not hold: 283 items are open, and agents filed 155
items after 2026-12-02 and closed 37. No list says which of the open items
the first run of SF-FLOWS-1 needs, and in which order. So each session
picks its own next item.

The owner restated the freeze on 2026-12-16: no new part starts until
SF-FLOWS-1 records one end-to-end run.

## What to do

- Read every open item. Mark each one as needed for the first run, or not.
- Keep one ranked list of the needed items in this file. The start is the
  list from finding 2 of the review, in SF-FLOWS-1:
  SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1, SF-WORKTYPE-SCRIPTS-GATE-1, SF-INTAKE-1,
  SF-DECIDER-WORKFLOW-1, SF-REVIEWER-SOURCE-MATCH-1, SF-CLOUD-REVIEWERS-1,
  SF-ACTIONS-HOST-PR-1 and SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1.
- Name the one host and the one set of work types that the first run uses
  (SF-COORDINATOR-HOST-CHOICE-1).
- Give each needed item a Stage 1 board order that matches its rank.

## What it must prove

- This file holds the ranked list, with one line for each item that says
  why the first run needs it.
- Each item on the list has a Stage 1 board line whose order matches its
  rank, and `./tools/Update-SfBoard.ps1` shows them in that order.
- Each open item not on the list says in one line why the first run does
  not need it, or the list names the reason for a group of items.

## The host and the work types of the first run

- **The host:** the GitHub Actions coordinator, in `factory-sandbox-public`.
  The owner decided it on 2026-12-16 (SF-COORDINATOR-HOST-CHOICE-1; design
  section 14.5).
- **The one set of work types:**
  - the GitHub Actions coordinator (`github-actions-coordinator`);
  - the decider workflow, with the decider GitHub App (SF-DECIDER-WORKFLOW-1);
  - the Claude cloud builder (`claude-cloud-builder`);
  - the Claude cloud reviewer and the Claude cloud security reviewer
    (SF-CLOUD-REVIEWERS-1).
- **The merge call:** the owner's merge command (design section 12). The
  merge workflow comes after the first run.
- **The job:** one item file on no risky path (SF-FIRST-RUN-SANDBOX-1).

No other work type is on. The Copilot set gets its own run after this one.

## The ranked list

Each line gives the rank, the item and why the first run needs it. The
board order of each item in `Stage 1: pieces` is its rank. "Owner's hands"
means that the owner does a step with his own account. "Owner's decision"
means that the owner chooses before the item is built.

1. SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: the install wrote only the scripts of
   the Copilot cloud agent, so no Claude cloud worker could start. Built on
   2026-12-16: the install now writes the scripts of each work type that is
   on and has a template. The two Claude cloud reviewers have theirs since
   2026-12-30 (SF-CLOUD-REVIEWERS-1).
2. SF-WORKTYPE-SCRIPTS-GATE-1: with a script missing, the coordinator writes
   a start record that no worker answers, and the job shows "The builder
   runs" with no end. Built on 2026-12-16: the coordinator reads the scripts
   before each worker start, and a missing script makes the job wait for
   the owner.
3. SF-WORKTYPE-STARTER-SET-1: the catalogue sets the cloud scheduled task
   coordinator, the PC builders and the PC reviewers on, and the GitHub
   Actions coordinator off. The install must write the one set above only.
   Built on 2026-12-16: the catalogue sets on only the starter set above.
   Every other work type is off. The script templates of the two Claude
   cloud reviewers came on 2026-12-30 (SF-CLOUD-REVIEWERS-1).
4. SF-INTAKE-1 and SF-JOB-TICKET-ITEM-PATH-1, built in one branch: no code
   made a job ticket from an item file, and the run starts at intake. A job
   ticket with no item file path makes the guard refuse as Not known, so
   the intake writer must name the path.
5. SF-INTAKE-HOURLY-1: intake makes the job ticket with `GITHUB_TOKEN`, and
   that write starts no run. The run with no issue does not step a job at
   To sort (`Select-SfJobsToStep`). So no run asks the decider (rank 8),
   and the job stays at To sort. Added on 2026-12-16 by the review of
   SF-INTAKE-1. Built on 2026-12-16: the run with no issue steps each job
   at To sort that does not wait for the owner. The run that makes a job
   ticket steps it in that run.
6. SF-DECIDER-WORKFLOW-1: no decider workflow exists, so no decider answer
   counts. A comment that the coordinator writes with `GITHUB_TOKEN` starts
   no workflow (design section 14.5). So on this host, the question comment
   cannot start the decider workflow. Design section 5 names
   `workflow_dispatch` as the other candidate.
   Owner's hands: the decider GitHub App's key and the Claude credential go
   into the sandbox as secrets.
   Built on 2026-12-28: the workflow, and the bootstrap's offer of it for a
   public target. The first run is also its first proof
   (SF-DECIDER-SANDBOX-1). The owner's hands are action 16 of
   `docs/owner-actions.md`.
7. SF-DECIDER-PROMPT-1: no prompt writes the answer comment that the
   coordinator reads. Built on 2026-12-16: the decider's prompt, and the
   code that writes its answer comment from the model's answer data. The
   decider workflow of rank 6 runs them; no model run is measured yet.
8. SF-DECIDER-FIRE-1: no step of the step table asks the decider about a
   job at To sort. Built on 2026-12-24: the coordinator writes the question
   and starts the decider workflow with `workflow_dispatch`. It asks nothing
   until the decider workflow of rank 6 is there and on.
9. SF-INTAKE-READY-1: no step moves a job from To sort to Ready
   (`Get-SfNextStep`, the To sort branch), so every job stops there. Built
   on 2026-12-24: the decider's answer eligible moves the job.
10. SF-DECIDER-SOURCE-1: its sandbox run proves that an answer from the
    decider GitHub App counts and the owner's own answer does not. Owner's
    hands: part 2 of action 16 of `docs/owner-actions.md` in the sandbox.
11. SF-DONE-MEANS-INTAKE-1: without it, each start record says that what
    "done" means is Not known. Built on 2026-12-25: the coordinator stores
    the decider's sentences before a job goes to Ready. The owner decided on 2026-12-03 that the
    first run has this proof (design section 14.10).
12. SF-CLOUD-START-ACTIONS-LABEL-1: no run shows that a start label from
    `github-actions[bot]` starts a Claude cloud task. If it does not, no
    worker starts. Owner's decision: a yes to the probe, which uses his
    Claude plan. Done 2026-12-28: the label starts the task.
13. SF-CLOUD-REVIEWERS-1: the scripts of the two Claude cloud reviewers were
    not built, and no PC worker is in the set. Decided 2026-12-30 by the
    owner, after a picture of where each part runs: the Claude reviews run in
    Anthropic's cloud. Built on 2026-12-30. SF-FIRST-RUN-SANDBOX-1 holds the
    sandbox run.
14. SF-REVIEWER-SOURCE-MATCH-1: a verdict counts only when the place of the
    reviewer and its trusted source match. A test proves it for the cloud
    reviewers of rank 13. Done 2026-12-28.
15. SF-ACTIONS-HOST-PR-SANDBOX-1: the session of the last reviewer opens the
    pull request, because the coordinator workflow cannot (SF-CI-AFTER-REVIEW-1,
    done 2026-12-31). No run in the public sandbox shows that its CI starts
    with no approval. Owner's decision: a yes to the probe, which uses his
    Claude plan.
16. SF-ACTIONS-HOST-EVENTS-1: no run shows that a finished CI run or a pull
    request event starts the coordinator workflow. The workflow has no
    hourly backstop, so a missed event leaves the job at CI.
17. SF-FIRST-RUN-SANDBOX-1: the public sandbox has no practice project, no
    install, and none of the GitHub Apps, secrets and cloud tasks of the
    run. Owner's hands.
18. SF-TEST-RECORD-WORKFLOW-1: no target has the workflow that runs the two
    test runs. Owner's decision: the owner decided on 2026-12-03 that the
    first run has the proof that the new test fails first. Today the check
    is off by default, and a job can merge with it off.
19. SF-TEST-RECORD-APP-1: the test record needs a GitHub App of its own.
    Owner's hands and owner's decision, as for rank 18.
20. SF-TEST-RECORD-SANDBOX-1: no sandbox run measures the test record
    workflow. Owner's decision, as for rank 18.

The recommendation for ranks 18 to 20: the first run goes with the test
record check off, and the second flow of SF-FLOWS-1 turns it on. The
owner's decision of 2026-12-03 stood until 2026-12-30. On that day the owner
decided as recommended: the first run goes with the check off.

The gaming check needs no new item: the reviewer templates already ask the
gaming question (`Templates/bootstrap/agents/reviewer.md`). The settings
file of the sandbox turns it on (SF-FIRST-RUN-SANDBOX-1).

## The open items that the first run does not need

Each group gives its reason, then its items. SF-FLOWS-1 is the run itself.

- **The other coordinator hosts.** The first run uses the GitHub Actions
  coordinator, whose lock is the concurrency group of its workflow. These
  items are for the cloud scheduled task as coordinator, its comment lock,
  or the Azure Functions app. They stay hosts for later:
  SF-ROUTINE-PROBES-1, SF-BOOTSTRAP-ROUTINE-1, SF-BOOTSTRAP-CI-WAKE-1,
  SF-PR-OPEN-ROUTINE-1, SF-COORDINATOR-MERGE-1, SF-COORDINATOR-SOURCE-1,
  SF-COORDINATOR-LIVE-1, SF-LOCK-RUN-COUNT-1, SF-LOCK-SIZE-1,
  SF-LOCK-UNREADABLE-1, SF-SANDBOX-COORDINATOR-EVENTS-1, SF-QUICK-START-2,
  SF-ROUTINE-OTHER-ACCOUNT-1, SF-TEST-RECORD-WAIT-CLAIM-1,
  SF-MERGE-COMMAND-LOCK-1, SF-MERGE-COMMAND-LOCK-SOURCE-1,
  SF-SANDBOX-REGISTRY-V2-1, SF-ONE-COORDINATOR-1.
- **The other tools and choices.** The first run uses one set of Claude
  work types. These items are for GitHub Copilot, other reviewers, other
  models, or the choice between tools:
  SF-COPILOT-AGENT-1, SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1,
  SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1, SF-COPILOT-AGENT-START-NO-PC-1,
  SF-COPILOT-AGENT-START-PRIVATE-MINUTES-1,
  SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1, SF-COPILOT-AGENT-START-TOKEN-PROBE-1,
  SF-COPILOT-AGENT-START-TOKEN-STEPS-1, SF-COPILOT-CI-APPROVAL-1,
  SF-COPILOT-CLI-1, SF-COPILOT-CLOUD-1, SF-COPILOT-FIX-ROUND-1,
  SF-COPILOT-REVIEW-SOURCE-1, SF-COPILOT-RUNNER-PROBE-1,
  SF-WORKER-START-GITHUB-1, SF-TOOL-PARITY-1,
  SF-TOOLS-COPILOT-2, SF-BOOTSTRAP-COPILOT-DETECT-1, SF-BOOTSTRAP-AGENTS-1,
  SF-AGENT-PROMPT-SANDBOX-COPILOT-1, SF-ACTION-BUILDER-1,
  SF-CLAUDE-ACTION-REVIEWER-1, SF-CLAUDE-CODE-REVIEW-ENTRY-1,
  SF-CLAUDE-CODE-REVIEW-PROBE-1, SF-ULTRAREVIEW-ENTRY-1,
  SF-ULTRAREVIEW-PROBE-1, SF-REVIEW-COMMANDS-ENTRY-1,
  SF-REVIEW-COMMANDS-PROBE-1, SF-REVIEW-BAKEOFF-1, SF-ROLE-CHOICE-1,
  SF-MODEL-CHOICE-1, SF-REVIEW-MODE-1, SF-GAMING-ROUTE-1,
  SF-MODEL-FAMILY-NAMES-1, SF-MODEL-FAMILY-STEP-HELP-1,
  SF-CATALOGUE-NEEDS-1, SF-REGISTRY-PROOF-1, SF-REGISTRY-REMOVE-1,
  SF-WORKTYPE-SCRIPTS-ROLES-1.
- **The owner's PC.** No worker of the first run runs on the PC:
  SF-PC-BASH-DENIAL-KEY-1, SF-PC-CLONE-LIMIT-1, SF-PC-COPILOT-DENIALS-1,
  SF-PC-COPILOT-SIGNIN-1, SF-PC-DESKTOP-TASK-RUN-1, SF-PC-OWN-END-DENIALS-1,
  SF-PC-PINNED-RELEASE-1, SF-PC-TOOL-SIGNIN-SANDBOX-1,
  SF-PC-WORKER-CLEAN-ENV-2, SF-PC-WORKER-FOLDER-MOVE-1,
  SF-PC-WORKER-FOLDERS-1, SF-PC-WORKER-SANDBOX-1, SF-PC-WORKER-TWO-PCS-1,
  SF-WORKER-START-PC-MAC-1, SF-WORKER-ADMIN-PC-ONLY-1,
  SF-WORKER-ADMIN-SCOPE-1, SF-WORKER-ADMIN-TOKEN-1, SF-WORKER-OS-ACCOUNT-1,
  SF-BOOTSTRAP-PLAN-KEY-1, SF-REVIEWERS-OFF-PC-1,
  SF-REVIEWER-RULES-CHECKOUT-1, SF-SUITE-LIMIT-1, SF-TEST-PATH-LENGTH-1,
  SF-WINDOWS-BUILDER-CLAUDE-1, SF-WINDOWS-BUILDER-RUNNER-1,
  SF-PC-SESSION-VARIABLE-FLAKE-1,
  SF-INSTALL-CLEAN-PC-1.
- **Runners and private targets.** The sandbox is public, and the builder
  runs in Anthropic's cloud:
  SF-ACTION-BUILDER-SANDBOX-1, SF-SELF-HOSTED-BUILDER-SANDBOX-1,
  SF-BUILDER-RUNNER-STARTER-1, SF-BUILDER-SETUP-FROM-CI-1,
  SF-SETTINGS-BUILDER-RUNNER-1, SF-ROUTE-RUNNER-HOST-1, SF-ACTIONS-SPEND-1,
  SF-READY-CLAUDE-APP-1, SF-CLOUD-PROXY-RECHECK-1.
- **The merge identity and the branch rules.** The owner's merge command
  makes the merge call of the first run (design section 12):
  SF-ACTIONS-HOST-MERGE-1, SF-MERGE-WORKFLOW-1, SF-MERGE-WORKFLOW-COPY-1,
  SF-MERGE-APP-CLIENT-ID-1, SF-MERGE-IDENTITY-BYPASS-1,
  SF-READY-MERGE-BYPASS-1, SF-READY-BYPASS-SCOPE-1, SF-READY-RULES-PROBE-1,
  SF-MERGE-PARENT-PROBE-1, SF-MERGE-COMMAND-409-1, SF-READY-TO-MERGE-1,
  SF-OUTSIDE-MERGE-CHECK-1, SF-REVIEWER-APP-1, SF-SECURITY-REVIEWER-APP-1.
- **Security items for a real target.** The run is in a sandbox, with
  made-up items and one item on no risky path. The freeze still lets these
  items through, and each comes before cut-over:
  SF-ACTIONS-HOST-IDENTITY-1, SF-COORDINATOR-IDENTITY-1,
  SF-OWNER-LABEL-RULE-1, SF-WORKER-UNTRUSTED-TEXT-1, SF-STRANGER-RUNS-1,
  SF-REST-POST-PATHS-1, SF-CI-RESULT-STEP-1 (done 2026-12-24),
  SF-CI-CONTINUE-ON-ERROR-1,
  SF-RISKY-GLOB-1, SF-RISKY-GLOB-2, SF-RISKY-FLOOR-3, SF-RISK-LABEL-CASE-1,
  SF-GUARD-RISK-LABEL-1,
  SF-GUARD-ATTACK-TESTS-LOCK-1, SF-GUARD-ATTACK-TESTS-RAW-1 (done
  2026-12-24), SF-GUARD-DUPLICATE-NAME-1, SF-GUARD-FIELD-KEYS-1,
  SF-GUARD-COMMIT-LINE-FEED-1,
  SF-TRUST-CROSS-FAMILY-REVIEW-1, SF-TRUST-CROSS-FAMILY-READ-1,
  SF-BUILDER-SOURCE-1, SF-AGENT-GUIDE-RISKY-PATH-1,
  SF-BOUNDARY-PROCESS-SCAN-1, SF-GATE-LIMITS-1, SF-SCAN-RECORD-1,
  SF-FACTORY-PIN-1, SF-BOOTSTRAP-VOUCH-2, SF-APP-LAUNCH-TOKEN-1,
  SF-APP-CSP-INLINE-1.
- **Failure paths and load.** The first run goes on the success path, with
  one job. These items are for a failure, a second job or a batch, and the
  later flows of SF-FLOWS-1 need them:
  SF-RUN-JOB-ISOLATION-1, SF-COORDINATOR-HEARTBEAT-1,
  SF-INTAKE-OWNER-REASON-1, SF-INTAKE-TRIGGER-1 (the item file of the run
  reaches `main` with a CI run, and that finished CI run starts intake),
  SF-INTAKE-CLOSED-READS-1 (the sandbox has few item files), SF-MAIN-NO-RUN-WAIT-1, SF-MAIN-MERGE-1,
  SF-READ-WAIT-TIME-1, SF-READ-WAIT-UNCOUNTED-1,
  SF-RUNNING-WORKER-NO-END-1, SF-WORKER-TIME-LIMIT-1, SF-WAKE-LABEL-1,
  SF-CLOUD-WORKER-CLAIM-1, SF-CLOUD-WORKER-STOP-1, SF-CLOUD-WORKER-NOISE-1,
  SF-GUARD-WAIT-OWNER-STEP-1, SF-GUARD-STALE-LOOP-1, SF-GUARD-READ-COST-1,
  SF-GUARD-VERSION-NONE-1, SF-OWNER-WAIT-REASON-1, SF-STOP-REASON-KILL-1,
  SF-STATUS-NO-ITEM-1, SF-LIMIT-RACE-1, SF-CI-FAIL-LIMIT-1,
  SF-CI-EVENT-ONE-JOB-1, SF-RATE-PAUSE-1, SF-RETRY-OVERWRITE-1,
  SF-SWEEP-SHORT-RUN-1, SF-COORDINATOR-READS-1, SF-JSON-LIST-READ-1,
  SF-ONE-WORKER-PER-KIND-1, SF-REVIEW-AFTER-CI-1, SF-REVIEWER-END-RECORD-1,
  SF-BUILDER-TESTS-BEFORE-PUSH-1, SF-TEST-RECORD-RUN-LIMIT-1,
  SF-TEST-RECORD-RUN-LIST-1, SF-CONTROL-ISSUE-JOBS-1, SF-SPEND-LIMIT-1,
  SF-FIXED-LIMITS-1, SF-STEP-DRAFT-PR-1, SF-PR-REVIEW-RECORD-1,
  SF-STEP-GUARD-JOIN-1, SF-START-RECORD-SCHEMA-1, SF-JOB-READER-1,
  SF-CONFLICT-NO-CI-PROBE-1, SF-BRANCH-RISK-LARGE-1.
- **Sandbox runs that the first run does, or that come after it.** The
  first run measures these parts on the way, or they are later flows:
  SF-FLOWS-1, SF-SANDBOX-1, SF-CLOUD-BUILDER-1, SF-CLOUD-TEST-TOOLS-1,
  SF-INTAKE-SANDBOX-1,
  SF-DECIDER-1, SF-DECIDER-SANDBOX-1, SF-ROUTE-INPUTS-SANDBOX-1,
  SF-COORDINATOR-GUARD-SANDBOX-1, SF-MERGE-PROOF-SANDBOX-1,
  SF-CI-CHECKRUN-PROBE-1, SF-CI-RESULT-READ-SANDBOX-1, SF-GAMING-SANDBOX-1,
  SF-FOOTER-EDIT-PROBE-1, SF-AGENT-PROMPT-SANDBOX-1, SF-FEATURES-1,
  SF-PRIORITY-1, SF-VERSIONS-1, SF-RELEASE-FLOW-1.
- **Later scope: the loops, priority, versions, releases, updates and the
  settings.** The freeze keeps each of these until SF-FLOWS-1 records the
  run:
  SF-OUTER-LOOP-1, SF-MEMORY-LOOP-1, SF-JUDGEMENT-QUESTIONS-1,
  SF-PRIORITY-DECIDER-1, SF-DIFFICULTY-1, SF-DONE-MEANS-OWNER-1,
  SF-DONE-MEANS-ITEM-CHANGE-1, SF-CHECK-SAYS-WHERE-1, SF-WEAK-TEST-CHECK-1,
  SF-ROUTE-PATHS-1, SF-ROUTE-PIN-1, SF-PATH-RECORD-1,
  SF-TEST-RECORD-SHOWN-1, SF-ITEM-FILING-CAP-1, SF-FACTORY-RELEASES-1,
  SF-RELEASE-RECORD-1, SF-FACTORY-VERSION-CHECK-1,
  SF-FACTORY-VERSION-QUESTION-1, SF-FACTORY-UPDATE-JOB-1, SF-SCHEMA-MOVES-1,
  SF-FACTORY-OWN-TARGET-1, SF-ACTIONS-WORKFLOW-UPDATE-1,
  SF-ACTIONS-GALLERY-1, SF-GALLERY-PUBLISH-1, SF-MODULE-PACKAGE-1,
  SF-SIGNING-1, SF-SETTINGS-2, SF-SETTINGS-3, SF-SETTINGS-4, SF-SETTINGS-5,
  SF-SETTINGS-FREEZE-1, SF-SETUP-LEVELS-1, SF-BOOTSTRAP-IMPORT-1,
  SF-BOOTSTRAP-BASE-RACE-1, SF-BOOTSTRAP-BRANCH-REUSE-1, SF-BOOTSTRAP-CI-2,
  SF-BOOTSTRAP-REMOVE-1, SF-DELIVERY-ROUTE-1, SF-PLAN-TABLE-1,
  SF-OWNER-SETUP-GUIDE-1, SF-SHARING-FILES-1.
- **The app.** The build session watches the first run on GitHub. Nothing
  that moves a job runs in the app (design rule 1):
  SF-APP-1, SF-APP-ACTION-LIMIT-1, SF-APP-ACTIONS-1, SF-APP-ANY-1,
  SF-APP-BACKLOG-DATA-1, SF-APP-CONNECTIONS-DATA-1, SF-APP-DEMO-BROWSER-1,
  SF-APP-FONTS-1, SF-APP-HONEST-1, SF-APP-LIVE-2, SF-APP-LOCAL-2,
  SF-APP-PAUSE-STATE-1, SF-APP-PICKER-READ-1, SF-APP-PROBE-1,
  SF-APP-PROPOSE-CHANGE-1, SF-APP-READ-GROWTH-1, SF-APP-REPO-DATA-1,
  SF-APP-RISKY-FLOOR-1, SF-APP-SAVED-VIEWS-1, SF-APP-SEARCH-NOT-KNOWN-1,
  SF-APP-SNAPSHOT-BOUNDARY-1, SF-APP-STALL-LINUX-1, SF-APP-TRENDS-DATA-1,
  SF-APP-VERSIONS-DATA-1, SF-APP-WORDS-1.
- **The factory's own documents, gates and CI.** These change this
  repository, not a target:
  SF-ARCH-REVIEW-1, SF-ARCH-PICTURE-CLOUD-WORKER-1, SF-ARCHITECTURE-DRIFT-1,
  SF-DESIGN-PICTURES-1, SF-DESIGN-SPLIT-1, SF-GUIDE-IMAGES-1,
  SF-GUIDE-OWNER-TASKS-1, SF-GUIDE-SANDBOX-1, SF-README-STATE-1,
  SF-LOOPS-SOURCE-LINK-1, SF-SEAM-WORD-1, SF-PRODUCT-NAMES-2,
  SF-SCHEMA-DESCRIPTION-VERSION-1, SF-SOURCE-HYGIENE-LINE-BREAKS-1,
  SF-GATES-2, SF-GUARD-MUTATION-CI-1, SF-CI-SHARD-1, SF-CI-WINDOWS-1,
  SF-TEST-SPEED-1, SF-RUNNER-STOP-1.

## Done (2026-12-16)

What changed:

- The owner decided on 2026-12-16 that the first run uses the GitHub
  Actions coordinator. SF-COORDINATOR-HOST-CHOICE-1 is DECIDED, and
  `docs/design.md` sections 3, 3a, 10, 12, 14.5 and 14.10,
  `docs/architecture.md` and `CLAUDE.md` say so.
- This file holds the ranked list of 20 items, the one set of work types,
  and one reason for each group of the other open items.
- Each listed item has a Stage 1 board line whose order is its rank.
  SF-CLOUD-REVIEWERS-1 and SF-REVIEWER-SOURCE-MATCH-1 moved from Open work to
  Stage 1. Each other Stage 1 item got a new order from 21 on, in its old
  order, so no two Stage 1 orders are the same.

How each item was checked against the code, not the item text alone:

- The install plans only the scripts of the Copilot cloud agent
  (`$plannedScripts` in `BootstrapPlan.ps1`), and the templates of the
  Claude cloud builder exist in `Templates/bootstrap/work-types/`.
- The catalogue sets `routines-coordinator`, the PC builders and the PC
  reviewers on, and `github-actions-coordinator` off.
- The step table leaves a job at To sort until a decider answer moves it,
  and no code makes that move (`Get-SfNextStep`).
- The coordinator workflow template has `pull-requests: read` and no
  schedule (`factory-coordinator.yml`).
- The coordinator writes `start:<kind>` after a start record
  (`Get-SfWorkerStartLabel`), and on this host it writes with
  `GITHUB_TOKEN`.
- An hourly or CI run skips the control issue already
  (`Select-SfJobsToStep`), so SF-CONTROL-ISSUE-JOBS-1 is not needed.
- The coordinator reads `.factory/settings.json` already
  (`Invoke-SfCoordinatorRun`), so SF-SETTINGS-3 is not needed for the run.

Found on the way, each filed as its own item:

- SF-CLOUD-START-ACTIONS-LABEL-1: no run shows that a start label from the
  GitHub Actions coordinator starts a Claude cloud task.
- SF-FIRST-RUN-SANDBOX-1: no item makes `factory-sandbox-public` ready for
  the first run.

Tests: the Ledger, SourceHygiene, NoLiveIdentifiers and FactoryWords tests,
and `./tools/Update-SfBoard.ps1` for the order. No code changed, so no
mutation check applies.

## Changed 2026-12-16 (review of SF-INTAKE-1)

- Ranks 4 and 5 are one line now: SF-INTAKE-1 and SF-JOB-TICKET-ITEM-PATH-1
  were built and closed in one branch.
- SF-INTAKE-HOURLY-1 is rank 5, with board order 5. Its old board order 44
  is free. No other rank moved.
- SF-INTAKE-TRIGGER-1, SF-INTAKE-SANDBOX-1 and SF-INTAKE-CLOSED-READS-1 are
  in the groups that the first run does not need.