# SF-WORKER-START-CLOUD-1: the cloud scheduled task of a Claude cloud work type runs its start script for its own start record

**DONE 2026-12-04.** PR: docs/sf-worker-start-cloud-1-sandbox. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code and sandbox run. SF-FLOWS-1 needs it.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORKER-START-CLOUD-1** | 2026-12-04. **A Claude cloud builder starts from the job ticket: in the sandbox, one label event started one cloud run, and the builder pushed its branch** |

## What it is

The owner decided on 2026-11-30 (SF-CLOUD-WORKER-START-DECISION-1): the
GitHub trigger on issue events starts a cloud worker, not the API trigger.
The end to end run of SF-FLOWS-1 needs this item: on a day with the PC
off, cloud jobs still start, finish and merge.

Design section 7 (How a worker starts), the place `anthropic-cloud`. This
item builds the fixed prompt of a cloud worker task (in `src/routines/`),
and the start, status and stop scripts of the Claude cloud builder as
templates for SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1. The prompt holds no job
details. SF-CLOUD-BUILDER-1 measured that a cloud scheduled task (formerly a
routine) can build one item.

## What it must prove

- The run chooses the start record by its author, and starts nothing for a
  start record with its end record, or for another work type.
- Two events at once do not start two workers for one start record.
- The race of design section 7: a run that reads the job ticket before the
  start record is there. Measure it, and build the answer (for example a
  label that the coordinator writes after the start record, as the wake
  label of section 14.4).
- Whether an issue trigger can have a filter (not verified).
- The count of runs for one job from Ready to Merged, against the spend
  limit (SF-SPEND-LIMIT-1).
- How the run gets PowerShell (the "Default" environment has none), as
  SF-ROUTINE-PWSH-1 does for the coordinator.
- What the stop script can do: no documented call stops a session (not
  verified).
- A mutation check for each rule.
- One sandbox run: a job from Ready to a pushed branch with the PC off.

## Built so far (2026-12-04)

Branch: `feat/sf-worker-start-cloud-1`. The item stays open: the sandbox
run is not done, and two proofs need it.

**What is built** (design section 7, How a worker starts, changed first):

- The fixed prompt `src/routines/cloud-worker.prompt.md`. It holds no job
  detail. It gets PowerShell with the same pinned lines as the coordinator
  prompt (SF-ROUTINE-PWSH-1), and a test holds the two prompts to the same
  lines.
- The command `Invoke-SfCloudWorkerStart` (exported). The prompt runs only
  this command to decide a start. The pure decision is
  `Get-SfCloudWorkerStartDecision`: the start record counts only from a
  coordinator source; nothing starts for a start record with its end
  record, for another work type, for a kind that the work type does not
  fill, for a stopped job, or for an issue that is not an open job ticket.
  A failed read is Not known.
- Two events at once: each run posts one claim comment, waits 10 seconds
  and reads again. Only the lowest claim after the start record starts the
  worker. A run takes the oldest start record with no claim, and a run
  whose claim lost looks for another one, at most 3 claims in one run.
- The command reads the pause as the coordinator does, and starts nothing
  while the factory is paused or the pause is Not known.
- The command reads the start script from the default branch and runs it
  through the new boundary function `Invoke-SfWorkerScript`, with a time
  limit. `refused` and `failed` write the end record with `failed`.
- The start, status and stop scripts of the Claude cloud builder, as
  templates in `src/SoftwareFactory/Templates/bootstrap/work-types/claude-cloud-builder/`.
  The status script answers `not-known`. The stop script answers `failed`:
  the cloud scheduled tasks page names no call that stops a session
  (https://code.claude.com/docs/en/routines.md, read 2026-12-04).
- The race. Measured in `factory-sandbox` on 2026-12-04 with read-only
  calls: the start record came 4 seconds and 2 seconds after the first
  label event of two starts. The answer: for a work type in Anthropic's
  cloud the coordinator removes an old label `start:<kind>`, posts the
  start record, and then adds the label. The next coordinator run writes a
  start label that a stopped run did not write.
- No schema changed.

**The proofs of this item:**

- The run chooses the start record by its author: proven by tests.
- Two events at once start one worker: proven by tests with a model of
  GitHub. Not proven with two real runs.
- The race: measured, and the answer is built and tested. Not proven with
  a real label event.
- Whether an issue trigger can have a filter: the page says that a trigger
  can take one action of a category, and it lists filter fields for pull
  requests only. A filter on a label name is not documented. Whether the
  trigger offers the action `labeled` alone is not verified.
- The count of runs for one job: not measured. It needs the sandbox run.
- PowerShell: the same pinned lines as the coordinator prompt.
- The stop script: it can stop nothing (SF-CLOUD-WORKER-STOP-1).
- A mutation check for each rule: done, see below.
- One sandbox run: not done. A builder session cannot make a cloud
  scheduled task.

**Tests.** `tests/unit/CloudWorkerStart.Tests.ps1` (95 tests: the decision,
the claim, the command with a model of GitHub, two events at once, a
kill-resume test at each write of the command, the three templates run as
real scripts, the time limit of the runner). `tests/unit/CloudWorkerRoutine.Tests.ps1`
(23 tests of the prompt and the README). `tests/unit/Coordinator.Tests.ps1`
(16 new tests: the order of the writes, no start label for a PC work type,
the repair, a kill-resume test at each of the 8 writes).

**Mutation checks.** 63 applied in the first run, 57 caught, 6 survived.
What happened to the 6:

- "A pull request starts" and "the read before the claim sees no start
  label": no test could reach either condition, because another check
  gives the same answer first. Both conditions are removed.
- "A start record that changed during the wait", "a job ticket that was
  not read", "a registry that did not come through its reader" and "the
  claim need sees no start label": each got a new test, and each was run
  again and caught.

The full suite then found that the coordinator's allow-list gate refused
the start label function, which read its kinds through `Get-Command`. The
function now names its three kinds, a test holds them to the kinds of the
start record writer, and one more mutation (no kind check) was caught.

The result: 62 rules, 62 mutations applied, 62 caught. The kinds: the 16
rules of the decision and the claim; 14 of the command; 2 of the runner; 8
of the templates; 14 of the start label and its repair; 8 of the prompt.

**The sandbox run that is left.** The setup:

- Target: `factory-sandbox` only. Its default branch needs the three
  scripts from the templates at `.factory/work-types/claude-cloud-builder/`,
  and a coordinator that runs the code of this branch.
- One cloud scheduled task with the prompt `src/routines/cloud-worker.prompt.md`,
  the two values replaced: the sandbox repository and
  `claude-cloud-builder`. `src/routines/README.md` gives the other settings.
- Then: one job from Ready to a pushed branch with the PC off, the count
  of runs that the job started, and two label events at once.

**New items filed:** SF-CLOUD-WORKER-STOP-1 (a stopped job does not stop a
cloud worker), SF-CLOUD-WORKER-CLAIM-1 (a run that stops after its claim
leaves a worker that never starts), SF-CLOUD-WORKER-NOISE-1 (claim comments
and the start label stay on the job ticket).

## Review round 1 (2026-12-04)

The independent review said FIX FIRST. Each finding, and what was done:

1. **A job with a start record and no worker.** From round 2 on, the label
   `start:<kind>` of the earlier start was still on the job ticket. A run
   that stopped between the start record and the remove of that label left
   the old label, so the repair wrote nothing and no label event came.
   Fixed: the order is now remove the old label, post the start record,
   add the label. A new kill-resume test starts with the label on the job
   ticket and stops the run before each of its 6 writes. It proves one
   start record, and one add of the label that comes after the record.
2. **One work type in two roles.** The command took the newest start
   record that runs, so of a reviewer and a security reviewer started in
   one step, one never started. Fixed: the command takes the oldest start
   record with no claim, each claim counts for one start record, and a run
   whose claim lost looks for another start record. The command does not
   read the label of the event: the session cannot give it as proof, and
   the oldest free start record gives each record its own run.
3. **The pause** (design section 14.2). Fixed: the command reads the pause
   with the coordinator's own reader. Paused, or Not known, starts nothing.
4. **A dropped event, or a failed PowerShell download,** leaves a start
   record with its label and no run. Added to SF-CLOUD-WORKER-CLAIM-1.
5. **Each remove of a label makes an `unlabeled` event,** which can start
   one more session (not verified). Added to SF-CLOUD-WORKER-NOISE-1.

Tests now: `CloudWorkerStart.Tests.ps1` 104, `Coordinator.Tests.ps1` 428.

Mutation checks of this round: 24 applied, 24 caught. 4 for the order of
the start label; 3 for the choice of the start record; 9 for which claim
counts for which start record; 6 for the command (look again, the limit of
3 claims, the two decisions); 2 for the pause. They replace the mutations
of the first run for the code that changed.

## Done (2026-12-04)

The code merged in pull request 79. This part records the sandbox run.

**The setup (factory-sandbox only).**

- Sandbox pull request 44 added the three scripts of `claude-cloud-builder`
  at `.factory/work-types/claude-cloud-builder/`, copied from the
  templates. It moved the registry from version 1 to version 2 and gave
  the work type its `agentFile`. With a version 1 registry the command
  prints "Agent file: none", so the worker has no agent file to read.
- Sandbox pull request 45 added the Paths and Needs lines to the item
  SB-SLUG-MAXLENGTH-1, so routing gives it to the cloud builder.
- One new cloud scheduled task, "factory-sandbox-cloud-builder": the prompt
  of `src/routines/cloud-worker.prompt.md` with the sandbox and
  `claude-cloud-builder`, tools Bash, Read, Glob, Grep, Edit and Write, no
  connectors, no schedule.
- Its GitHub trigger: the event `issues.labeled`, with the filter
  `issue.labels` in `start:builder`. The server kept the filter. So the
  issue trigger can have a filter (measured).

**The run (job ticket 46 in factory-sandbox).**

1. The job ticket was opened with `factory:ready` and `size:S`. The
   coordinator task started no run in 15 minutes: it fired on no issue
   event (SF-SANDBOX-COORDINATOR-EVENTS-1).
2. One coordinator run, started by hand with no issue, routed job 46 to
   `claude-cloud-builder`, wrote the status comment, the start record, then
   the label `start:builder`.
3. That one label event started one cloud worker run. The run downloaded
   the pinned PowerShell, ran `Invoke-SfCloudWorkerStart`, and got
   `Start: yes`. It posted one claim comment.
4. The worker read the agent file and the start record, built the item on
   branch `factory/job-46` (commit `d9749f9`), pushed, and posted the end
   record `end worker builder round 1 commit none result finished`.
5. No PC worker took part.

**The measurements.**

- Runs for one job, Ready to a pushed branch: one coordinator run and one
  cloud worker run. The count from Ready to Merged belongs to SF-FLOWS-1.
- The race of design section 7: the label event came after the start
  record, so the run found it. The fix of review round 1 holds in a real
  run.
- Two events at once: not measured in a real run. The unit tests prove the
  claim rule. Only one label event came.
- The cloud worker could not install Pester: the network of the "Default"
  environment refuses `www.powershellgallery.com` (HTTP 403 from the proxy).
  The worker checked the cases by hand and said so in its end record. CI
  runs the tests. Owner action 3 already holds this.
- The stop script: not measured (SF-CLOUD-WORKER-STOP-1).

**State left.** Both cloud scheduled tasks are switched off again. Job 46
stays at `factory:building` with its end record; the next coordinator run
reads the worker.

**New item filed:** SF-SANDBOX-COORDINATOR-EVENTS-1.