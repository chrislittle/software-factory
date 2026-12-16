# SF-MERGE-COMMAND-WRITERS-1: the merge command and the coordinator write labels and the status comment with one writer

**OPEN.** Filed 2026-11-29 by SF-MERGE-COMMAND-1. Kind: code.

> **Open board** | Stage 1: pieces | 29 | **SF-MERGE-COMMAND-WRITERS-1** | **The merge command has its own label removal and status comment edit beside the coordinator's** |

## What it is

The merge command needs two issue writes that the general REST call on main
cannot make: the removal of one label (DELETE) and the edit of the status
comment (PATCH). Branch `feat/sf-coordinator-1` adds the same two writes for
the coordinator (`Set-SfCoordinatorLabels`, `Set-SfCoordinatorStatusComment`,
and PATCH and DELETE in `Invoke-SfGitHubRest`). That branch was not on main,
so SF-MERGE-COMMAND-1 wrote `Remove-SfJobLabel` and
`Set-SfJobStatusCommentBody` in
`src/SoftwareFactory/Private/external/MergeCommandGitHub.ps1`, each fixed to
its own path shape.

Two writers for one write can drift apart: a fix to one (a retry, a new
status code) misses the other.

## What it must prove

- When SF-COORDINATOR-1 is on main: the merge command uses the coordinator's
  label and status comment writers, and its own two are removed.
- The merge call stays the one PUT, in its own function
  (`tests/unit/MergeCommand.Tests.ps1` holds that rule).
- `tests/unit/MergeCommand.Tests.ps1` passes with the mocks moved to the
  coordinator's writers.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 14 (later): no cache, and the same reads again in each run; two writers of the status comment; CI does not run the guard's mutation list; `Get-SfNextStep` has 587 lines.
