# Routines

The Claude Code routines the factory uses (design section 5). Each routine
has a fixed prompt in this folder. A job's details never go into a prompt:
a routine run right after its prompt changes can run the old prompt
(measured in SF-CLOUD-BUILDER-1). Each job's details live on GitHub.

The coordinating session makes and changes each routine on claude.ai, after
the review of the branch that changes its prompt. No factory code makes or
changes a routine.

## The model of each task

This section is for the four prompts below. The factory fixes no version of a
model for a cloud scheduled task (design section 7, The newest Claude model;
SF-MODEL-NEWEST-1). The registry of the target says which model the owner wants,
in the field `model` of the work type. Write the matching value in the model
field of the task:

| `model` in the registry | Model field of the task | What the task uses |
|---|---|---|
| Newest Claude Opus | `opus` | The newest Opus. This is the default. |
| Newest Claude Sonnet | `sonnet` | The newest Sonnet |
| Newest Claude Haiku | `haiku` | The newest Haiku |
| Newest Claude Fable | `fable` | The newest Fable |
| `claude-opus-5-6` | `claude-opus-5-6` | This one version, until you change it |

- The field is `job_config.ccr.session_context.model` of the task. Only `opus` is
  measured: a sandbox task with it ran on 2026-12-31, and its session used
  `claude-opus-5-6`. The other words are names of Claude Code
  (https://code.claude.com/docs/en/model-config.md, read 2026-12-31), and they
  are to prove in a task.
- Nobody checked if the model selector on claude.ai offers a family with no
  version. If it does not, use `/schedule update` in Claude Code, and ask for
  the word in this field. Then read the task back, and make sure that the field
  holds the word and not a version.
- Change the model between two jobs, never while a worker runs.
- A target that is installed keeps its own registry and its own tasks. To move it
  to the newest model, change both (`docs/owner-actions.md`, action 22).
- These words are for a cloud scheduled task only. Claude Managed Agents takes an
  exact model id (design section 7, The newest Claude model).
- To lock one version, write its exact id in the registry with a pull request,
  and in the field of the task. The factory does not compare the two.
- A task moves to a newer version by itself, on the day that Anthropic moves the
  name. The factory does not test that version first. If the cloud workers fail
  after a move, lock the last version that worked.

## The coordinator routine

One routine for each target repository.

- Prompt: the text of `src/routines/coordinator.prompt.md`, with
  `<owner>/<repo>` replaced by the target repository. Nothing else changes.
- Repositories: the software-factory repository and the target repository.
- Triggers: the target's issue events and pull request events, and the
  hourly schedule `41 * * * *` (the backstop; measured in
  SF-ROUTINE-PROBES-1).
- On a public target, any GitHub account can comment, and each comment
  starts a run from the owner's Claude plan. The owner limits comments to
  collaborators (design section 13, The comment limit). The routine itself
  does not stop a stranger (SF-STRANGER-RUNS-2).
- Model: `opus`, or the owner's choice (The model of each task, above).
- Tools: Bash, Read, Glob and Grep.
- Connectors: none. Make the routine with `clear_mcp_connections: true`.
- Environment: the "Default" cloud environment. The coordinator needs
  GitHub and one pinned file of the PowerShell GitHub release; it installs
  nothing from the PowerShell Gallery.

Why no connectors: a routine made with no connector list got every connector
of the account (measured in SF-ROUTINE-PROBES-1). The coordinator reads and
writes only GitHub, through `gh api` in the factory's own code.

Why a merge needs the owner first: the routine's auto mode safety check
refused the merge call (SF-ROUTINE-PROBES-1, probe 3). Who makes the merge
call is the owner's decision (`docs/owner-actions.md`). A job the guard
allows waits at CI, and its status comment names the merge command
(SF-COORDINATOR-GUARD-1). The coordinator makes no merge call.

Why no push notification: in two runs on 2026-11-29, the coordinator cloud
scheduled task (formerly a routine) sent a push notification to the owner's
phone by itself. The owner wants a push notification only for a question to
the owner. The prompt forbids it.

## The cloud worker task

One cloud scheduled task for each builder work type that runs in Anthropic's
cloud, in each target repository (design section 7, How a worker starts).
The reviewers have their own prompts (The cloud reviewer tasks, below).

- Prompt: the text of `src/routines/cloud-worker.prompt.md`, with
  `<owner>/<repo>` replaced by the target repository and `<work type>`
  replaced by the key of the work type. Nothing else changes.
- Repositories: the software-factory repository and the target repository.
- Trigger: the target's issue events, the action `labeled` only, with the
  filter "issue labels include `start:<kind>`" (measured in factory-sandbox
  on 2026-12-04, SF-WORKER-START-CLOUD-1). No schedule.
- Model: `opus`, or the owner's choice (The model of each task, above).
- Tools: Bash, Read, Glob, Grep, Edit and Write.
- Environment: the "Default" cloud environment, or another cloud environment
  that the owner names. Its network must let the session get to each address
  that the prompt downloads from. The worker gets Pester and
  PSScriptAnalyzer from two pinned files (The pinned test tools, below). It
  installs nothing from the PowerShell Gallery. That step is to prove in a
  live cloud run (SF-CLOUD-TEST-TOOLS-1).

Make the task with no connector, as the coordinator routine.

Why the task starts on a label: the coordinator writes the label
`start:<kind>` after the start record of a cloud worker. So the run of that
label event finds the start record on the job ticket. A run of an earlier
event can find no start record, and it starts nothing.

The filter reads the labels that the issue has, not the label of the event
(measured in `factory-sandbox-public` on 2026-12-30,
SF-CLOUD-WORKER-NOISE-1). While a start label is on the job ticket, each added
label starts one more session, which does no work. So the coordinator removes
the start label when it reads the claim comment of the run, and before it adds
another label. Do not add a start label by hand: the coordinator removes it
when no worker needs it. The claim comments stay.

Why the prompt holds no job detail: the command `Invoke-SfCloudWorkerStart`
reads the job ticket and decides the start. The session works only when the
first line that the command prints is `Start: yes`.

Why the worker reads its job with `Get-SfWorkerJobText`: any GitHub account
can comment on a job ticket of a public target. The command prints only the
start record of the coordinator and the trusted records of the job (design
section 7, What a worker reads as its task; SF-WORKER-UNTRUSTED-TEXT-1).
Paste a prompt with this command into each cloud worker task before the
target gets agent definitions that name the command. A worker with an older
prompt and the new definitions posts the end record with `failed`.

A builder opens no pull request (design section 14.5, Who opens the job's pull
request; SF-CI-AFTER-REVIEW-1). Paste the new prompt into each cloud worker
task. An older prompt names `Open-SfJobPullRequest`. The command now refuses a
builder, so nothing opens before the review. Replace an older builder
definition of the target too. The bootstrap does not do that (An older agent
definition, below).

Why two events start one worker: each run posts a claim comment on the job
ticket, waits, and reads the job ticket again. Only the lowest claim starts
the worker. A run whose claim lost looks for another start record of the
work type that has no claim. The second line of the claim can be the page of
the session on claude.ai (`Session: https://claude.ai/code/session_...`). The
control panel shows it as a link. It needs a sign-in to Claude, and it decides
nothing. The line after it, or the second line when there is no session line, is
`Model: <id>`: the model that the session used at its start, for example
`Model: claude-opus-5-6`. The command reads the id from the log of the session.
If it cannot, the line is `Model: Not known`. The control panel shows it as the
model used, and it decides nothing.

The start, status and stop scripts of the work type must be on the default
branch of the target, at the paths that the work-type registry names. The
templates for the Claude cloud builder are in
`src/SoftwareFactory/Templates/bootstrap/work-types/claude-cloud-builder/`.

The step of the prompt that gets PowerShell is the same in all four prompts.
Change them together.

Why a prompt names `gh api` for the end record: the GitHub proxy of a cloud
session refuses GitHub's GraphQL interface, so `gh issue` and `gh pr` get an
error
(https://code.claude.com/docs/en/cloud-environments, GitHub proxy, read
2026-12-30). The same page names `gh api` with a REST path as the way. No
sandbox run measured the comment call yet (SF-FIRST-RUN-SANDBOX-1).

## The cloud reviewer tasks

Two cloud scheduled tasks in each target repository: one for the Claude cloud
reviewer, and one for the Claude cloud security reviewer (design section 5,
Who writes each record; SF-CLOUD-REVIEWERS-1). No sandbox run has used them
yet (SF-FIRST-RUN-SANDBOX-1).

| | Reviewer | Security reviewer |
|---|---|---|
| Work type | `claude-cloud-reviewer` | `claude-cloud-security-reviewer` |
| Prompt | `src/routines/cloud-reviewer.prompt.md` | `src/routines/cloud-security-reviewer.prompt.md` |
| Label of the trigger | `start:reviewer` | `start:security-reviewer` |

Make each task with these values:

1. Prompt: the text of the prompt file, with `<owner>/<repo>` replaced by the
   target repository. Nothing else changes: the work type is in the text.
2. Repositories: the software-factory repository and the target repository.
3. Trigger: the target's issue events, the action `labeled` only, with the
   filter "issue labels include" and the label of the table. No schedule.
4. Tools: Bash, Read, Glob, Grep and Write. Write is for the report file, in
   a new temporary folder. Do not give Edit: a reviewer changes no code.
5. Connectors: none. Make the task with `clear_mcp_connections: true`, as the
   coordinator routine.
6. Environment: the "Default" cloud environment, or another cloud
   environment that the owner names. A reviewer downloads only the pinned
   PowerShell file.
7. Model: `opus`, or the owner's choice (The model of each task, above).

The start, status and stop scripts must be on the default branch of the
target. The bootstrap writes them. Their templates are in
`src/SoftwareFactory/Templates/bootstrap/work-types/claude-cloud-reviewer/`
and `src/SoftwareFactory/Templates/bootstrap/work-types/claude-cloud-security-reviewer/`.
Replace an older reviewer definition of the target too: it tells the reviewer
to run a test and to copy the record line, it does not name the command
that posts the record, and it has no tables of what the reviewer read.

Why a reviewer runs `Open-SfJobPullRequest` after its record: the pull request
opens only after the review, so the CI does not run on code that the review
sends back. The coordinator in GitHub Actions opens none (design section 14.5,
Who opens the job's pull request; SF-CI-AFTER-REVIEW-1). The command reads the
job ticket fresh and decides. It opens nothing after `FIX FIRST`, while a
second reviewer still works, while the factory is paused, or on another commit.
It opens at most one pull request, writes one note on the job ticket, and never
merges.

**After an update of the factory, paste the new text into all three tasks:**
the builder, the reviewer and the security reviewer. If the target has a copy of
the module (`.factory/module/`), merge the pull request with the new copy first.
An older copy gives each job to the owner at the SHIP, and then the command
opens nothing (design section 14.5, An update of the factory). With an older reviewer
prompt nobody runs the command. The coordinator cloud scheduled task then opens
the pull request. On the GitHub Actions host the job waits for the owner, 15
minutes after the review.

**The tables of what the reviewer read** (design section 5, What a reviewer
read; SF-REVIEW-READS-ALL-1). `Publish-SfReviewRecord` refuses a report that
leaves out a changed file. A cloud session runs the newest commit of the
factory, so the check also reads the report of a target with older files. The
older agent definition does not name the tables. Then the command refuses the
first report and prints the form and each missing file, and the reviewer
corrects its report one time, with `-SecondTry`. Then a report with `FIX FIRST`
is posted also with a wrong table, so no finding is lost. If a report that
passes is refused again, the job waits for the owner. So replace the agent definitions of the builder, the
reviewer and the security reviewer first, then paste the new text into the two
reviewer tasks.

**An older agent definition.** The bootstrap writes an agent definition only
when the target has no file at that path. It never changes one that is there,
and no part of the factory updates one yet (SF-FACTORY-UPDATE-JOB-1). So
delete the older file in a pull request of the target, merge it, and run the
bootstrap again. If the owner changed that file, keep his text: put the new
rules into the file by hand, from
`src/SoftwareFactory/Templates/bootstrap/agents/`.

What the prompt makes sure of:

- The reviewer takes its rules from the default branch. Step 8 checks out the
  rules commit of the start record, and reads the branch only through git.
- The reviewer reviews one commit: the start commit. The record line names
  that commit, and the guard takes the record for no other one.
- The reviewer runs no code of the branch. The session holds the owner's
  GitHub access, so a script of the branch could use it. CI runs the tests.
- The report goes from a file to the job ticket with
  `Publish-SfReviewRecord`. No text of the branch gets into a shell command.
  The command posts at most one comment. It posts none for a report that
  passes and leaves out a changed file.
- The code decides if the pull request opens, never the reviewer.
- The reviewer writes no code, and it pushes nothing and merges nothing.

Why no permission prompt is expected: the page of the cloud scheduled tasks
says that a session "begins in auto mode unless auto mode is unavailable"
(https://code.claude.com/docs/en/routines.md, read 2026-12-30). In auto mode
a classifier, not a prompt, checks an action. A prompt can still come from an
ask rule, or after the classifier blocked 3 actions in a row or 20 in total
(https://code.claude.com/docs/en/permission-modes.md, read 2026-12-30). So the
target must have no ask rule in `.claude/settings.json` for `git`, `pwsh` or
`gh`. That a run ends with no permission prompt is to prove in the sandbox.

## The pinned PowerShell version

This section says "cloud scheduled task", the new name of a Claude Code
routine. The folder and the file names keep the old name.

The "Default" cloud environment has no `pwsh` on PATH. Two runs of the
factory-sandbox coordinator cloud scheduled task measured this on
2026-11-29. The same runs measured the network:

- The releases/latest page of the PowerShell repository answers HTTP 403
  through the environment's egress proxy.
- The GitHub REST interface for that repository is refused.
- The direct address of one release file answers HTTP 200.

So step 3 of the prompt downloads one pinned file from its exact address.
It checks the file's SHA256 hash before it extracts the file. If the
download or the check fails, the cloud scheduled task reports the error and
stops.

Only the prompt holds the version and the hash: the `url=` line and the
`sha256=` line of step 3. The hash is the value that the release publishes
for that file, in its `hashes.sha256` file and in its release notes (both
read 2026-11-29). The two values agree. A download of the file on
2026-11-29 gave the same hash.

To change the version:

1. Read the new release's `hashes.sha256` file. It is UTF-16 text.
2. Change the `url=` line and the `sha256=` line together, in one branch,
   in all four prompts.
3. Run `tests/unit/CoordinatorRoutine.Tests.ps1`,
   `tests/unit/CloudWorkerRoutine.Tests.ps1` and
   `tests/unit/CloudReviewerRoutine.Tests.ps1`.
4. After the review, paste each new prompt into its cloud scheduled task.

## The pinned test tools

The cloud worker prompt only. The coordinator and the reviewers run no tests.

The proxy of the "Default" cloud environment refuses
`www.powershellgallery.com` (HTTP 403) and `www.nuget.org/api/v2`. The
sandbox run of SF-WORKER-START-CLOUD-1 measured this on 2026-12-04: the
cloud builder could not install Pester, and it pushed code that it had not
tested. One cloud probe run on the same day measured two kinds of address
that answer HTTP 200: the Pester file in the flat container of
api.nuget.org, and a release file of PSScriptAnalyzer on github.com.

So step 9 of the prompt downloads two pinned files, at the versions that
CI pins (`.github/workflows/ci.yml`, `tools/Invoke-SfTests.ps1`):

- Pester, from the flat container of api.nuget.org.
- PSScriptAnalyzer, from its release on github.com. api.nuget.org has no
  PSScriptAnalyzer file of the pinned version (HTTP 404).

The step checks the SHA256 hash of each file before it extracts the file.
It extracts each file into a new empty folder in
`$HOME/.local/share/powershell/Modules`. That folder is on `PSModulePath`
by default on Linux (https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_psmodulepath,
read 2026-12-04). Then it imports both modules at the pinned versions. If
a command fails, the worker runs no test that needs the two modules, and
the second line of its end record is `Tests: not run.`.

In step 10 a builder runs the tests of the target before the push, after
the last change. If a test fails, the builder tries to fix it. Then the
builder pushes, also when a test still fails, and its end record says
`finished`. It never keeps its commits back: CI fails on that head, and the
step table sends the job back to a builder (design section 7, The test
tools of a cloud worker).
The second line of every end record of a builder says what the tests did:
`Tests: passed.`, `Tests: failed.` or `Tests: not run.`. The coordinator
reads only the first line, so the second line is for the owner. CI runs
the tests again after the push.

Only the prompt holds the addresses, the versions and the hashes: the
`curl` lines and the `sha256sum` lines of step 9. The source of each hash:

- Pester: measured only. Nobody publishes a SHA256 value for this file.
  The download on the PC on 2026-12-04 had the SHA512 value that nuget.org
  publishes in its catalog entry for that version (`packageHash`), so the
  file is the file that nuget.org published.
- PSScriptAnalyzer: published and measured. GitHub gives the value in the
  `digest` field of the release file, in the REST answer for the release
  (read 2026-12-04). The download on the PC gave the same value.

The Pester file of nuget.org holds the module in its `tools` folder. So the
step moves the files of that folder into the version folder of Pester
(measured on the PC on 2026-12-04).

To change a version:

1. Change it in CI and in `tools/Invoke-SfTests.ps1` first.
2. Download the new file from the same address pattern, and compute its
   SHA256 hash. Compare it with the published value, where there is one.
3. Change the `curl` line, the `sha256sum` line, the folder and the import
   of that tool together, in one branch.
4. Run `tests/unit/CloudWorkerRoutine.Tests.ps1`.
5. After the review, paste the new prompt into each cloud worker task.
