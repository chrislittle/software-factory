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
2. Change the `url=` line and the `sha256=` line together, in one branch.
3. Run `tests/unit/CoordinatorRoutine.Tests.ps1`.
4. After the review, paste the new prompt into the cloud scheduled task.
