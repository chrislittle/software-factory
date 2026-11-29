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
  GitHub and the PowerShell GitHub release; it installs nothing from the
  PowerShell Gallery.

Why no connectors: a routine made with no connector list got every connector
of the account (measured in SF-ROUTINE-PROBES-1). The coordinator reads and
writes only GitHub, through `gh api` in the factory's own code.

Why a merge needs the owner first: the routine's auto mode safety check
refused the merge call (SF-ROUTINE-PROBES-1, probe 3). Who makes the merge
call is the owner's decision (`docs/owner-actions.md`). Until then, a job the
guard allows waits at CI.
