# Routines

The Claude Code routines the factory uses (design section 5). Each routine
has a fixed prompt in this folder. A job's details never go into a prompt:
a routine run right after its prompt changes can run the old prompt
(measured in SF-CLOUD-BUILDER-1). Each job's details live on GitHub.

The coordinating session makes and changes each routine on claude.ai, after
the review of the branch that changes its prompt. No factory code makes or
changes a routine.

## The coordinator routine

One routine for each target repository.

- Prompt: the text of `src/routines/coordinator.prompt.md`, with
  `<owner>/<repo>` replaced by the target repository. Nothing else changes.
- Repositories: the software-factory repository and the target repository.
- Triggers: the target's issue events and pull request events, and the
  hourly schedule `41 * * * *` (the backstop; measured in
  SF-ROUTINE-PROBES-1).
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

One cloud scheduled task for each work type that runs in Anthropic's cloud,
in each target repository (design section 7, How a worker starts).

- Prompt: the text of `src/routines/cloud-worker.prompt.md`, with
  `<owner>/<repo>` replaced by the target repository and `<work type>`
  replaced by the key of the work type. Nothing else changes.
- Repositories: the software-factory repository and the target repository.
- Trigger: the target's issue events, the action `labeled` only, with the
  filter "issue labels include `start:<kind>`" (measured in factory-sandbox
  on 2026-12-04, SF-WORKER-START-CLOUD-1). No schedule.
- Tools: Bash, Read, Glob, Grep, Edit and Write.
- Environment: the "Default" cloud environment. The worker gets Pester and
  PSScriptAnalyzer from two pinned files (The pinned test tools, below). It
  installs nothing from the PowerShell Gallery.

Make the task with no connector, as the coordinator routine.

Why the task starts on a label: the coordinator writes the label
`start:<kind>` after the start record of a cloud worker. So the run of that
label event finds the start record on the job ticket. A run of an earlier
event can find no start record, and it starts nothing.

Why the prompt holds no job detail: the command `Invoke-SfCloudWorkerStart`
reads the job ticket and decides the start. The session works only when the
first line that the command prints is `Start: yes`.

Why two events start one worker: each run posts a claim comment on the job
ticket, waits, and reads the job ticket again. Only the lowest claim starts
the worker. A run whose claim lost looks for another start record of the
work type that has no claim.

The start, status and stop scripts of the work type must be on the default
branch of the target, at the paths that the work-type registry names. The
templates for the Claude cloud builder are in
`src/SoftwareFactory/Templates/bootstrap/work-types/claude-cloud-builder/`.

The step of the prompt that gets PowerShell is the same in both prompts.
Change both together.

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
   in both prompts.
3. Run `tests/unit/CoordinatorRoutine.Tests.ps1` and
   `tests/unit/CloudWorkerRoutine.Tests.ps1`.
4. After the review, paste the new prompt into the cloud scheduled task.

## The pinned test tools

The cloud worker prompt only. The coordinator runs no tests.

The proxy of the "Default" cloud environment refuses
`www.powershellgallery.com` (HTTP 403) and `www.nuget.org/api/v2`. The
sandbox run of SF-WORKER-START-CLOUD-1 measured this on 2026-12-04: the
cloud builder could not install Pester, and it pushed code that it had not
tested. One cloud probe run on the same day measured two addresses that
answer HTTP 200:

- `https://api.nuget.org/v3-flatcontainer/pester/5.9.1/pester.5.9.1.nupkg`
- the release file of PSScriptAnalyzer 1.23.0 on github.com, at the same
  address pattern as the 1.25.0 file below

So step 9 of the prompt downloads two pinned files, at the versions that
CI pins (`.github/workflows/ci.yml`, `tools/Invoke-SfTests.ps1`):

- Pester 5.9.1:
  `https://api.nuget.org/v3-flatcontainer/pester/5.9.1/pester.5.9.1.nupkg`
- PSScriptAnalyzer 1.25.0:
  `https://github.com/PowerShell/PSScriptAnalyzer/releases/download/1.25.0/PSScriptAnalyzer.1.25.0.nupkg`

The step checks the SHA256 hash of each file before it extracts the file.
It extracts each file into a new empty folder in
`$HOME/.local/share/powershell/Modules`. That folder is on `PSModulePath`
by default on Linux (https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_psmodulepath,
read 2026-12-04). Then it imports both modules at the pinned versions. If
a command fails, the worker runs no test that needs the two modules, and
the second line of its end record is `Tests: not run.`.

Only the prompt holds the versions and the hashes. The source of each hash:

- Pester: measured only. Nobody publishes a SHA256 value for this file.
  The download on the PC on 2026-12-04 had the SHA512 value that nuget.org
  publishes in its catalog entry for Pester 5.9.1 (`packageHash`), so the
  file is the file that nuget.org published.
- PSScriptAnalyzer: published and measured. GitHub gives the value in the
  `digest` field of the release file, in the REST answer for the release
  `1.25.0` (read 2026-12-04). The download on the PC gave the same value.

The Pester file of nuget.org holds the module in its `tools` folder. So the
step moves the files of that folder into `Pester/5.9.1` (measured on the PC
on 2026-12-04).

To change a version:

1. Change it in CI and in `tools/Invoke-SfTests.ps1` first.
2. Download the new file from the same address pattern, and compute its
   SHA256 hash. Compare it with the published value, where there is one.
3. Change the address line and the hash line together, in one branch.
4. Run `tests/unit/CloudWorkerRoutine.Tests.ps1`.
5. After the review, paste the new prompt into each cloud worker task.
