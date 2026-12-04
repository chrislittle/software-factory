# SF-WORKER-START-CLOUD-1: the cloud scheduled task of a Claude cloud work type runs its start script for its own start record

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code and sandbox run. SF-FLOWS-1 needs it.

> **Open board** | Stage 1: pieces | 50 | **SF-WORKER-START-CLOUD-1** | **The code that starts a Claude cloud builder is built and tested. One job through the cloud scheduled task in the sandbox is not run yet** |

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
  worker.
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
  cloud the coordinator writes the label `start:<kind>` after the start
  record, and the next coordinator run writes a start label that a stopped
  run did not write.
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
