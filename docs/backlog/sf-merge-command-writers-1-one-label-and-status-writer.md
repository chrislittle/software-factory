# SF-MERGE-COMMAND-WRITERS-1: the merge command and the coordinator write labels and the status comment with one writer

**DONE 2026-12-16.** PR: fix/sf-merge-command-writers-1-one-writer. Filed 2026-11-29 by SF-MERGE-COMMAND-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-MERGE-COMMAND-WRITERS-1** | 2026-12-16. **The merge command and the pause of Start-SfApp write labels and the status comment with the coordinator's writers.** |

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

## Done (2026-12-16)

**What was built.** SF-COORDINATOR-1 is on main, so the move is done:

- `Invoke-SfJobMerge` writes the labels with `Set-SfCoordinatorLabels`
  (one call: add `factory:merged`, then remove `factory:ci`) and the status
  comment with `Set-SfCoordinatorStatusComment`, on the job ticket.
- The merge command writes the status comment only when the plan has a body
  AND a comment id. The coordinator's writer posts a new comment for no id,
  and the merge command never posts one (design section 5).
- `Invoke-SfAppOwnerAction` (the pause and resume of `Start-SfApp`) used the
  same old writers. It writes with `Set-SfCoordinatorLabels` too (a sibling
  place of the same rule).
- `Add-SfJobLabel`, `Remove-SfJobLabel` and `Set-SfJobStatusCommentBody` are
  removed from `MergeCommandGitHub.ps1`. The merge call stays the one PUT, in
  its own function.

**Tests.** `MergeCommand.Tests.ps1`: the fake GitHub mocks the coordinator's
writers in their order, so every merge and kill-resume case runs against
them; new cases check the one call of each writer on issue 7 of the target,
no status write with no comment id, no old writer left in the module, and
that only `CoordinatorGitHub.ps1` edits a comment, removes a label or adds a
label to an issue (with planted forms). The old writers' cases (escaped
DELETE path, 404 counts as removed, 502 retried 4 times, 401 once, `.` and
`..` refused, PATCH on the id) run against the coordinator's writers.
`GitHubRetry.Tests.ps1`, `AppServer.Tests.ps1` and `AppDemo.Tests.ps1` use
the coordinator's writer.

**Mutation checks: 7 applied, 7 caught.**

- M1 the status write without the comment id gate: caught (no status comment
  with no comment id).
- M2 the labels on the pull request number: caught (2 tests).
- M3 the labels to add and remove swapped: caught (9 tests, the kill-resume
  cases among them).
- M4 the status comment on the pull request number: caught.
- M5 pause removes the label: caught. M6 resume adds it: caught.
- M7 a label removal writer back in `MergeCommandGitHub.ps1`: caught (2
  tests).

**Found on the way.** `Remove-SfJobLabel` also refused a label name with a
slash or a capital letter. The coordinator's writer escapes the name, so a
slash stays inside one path part, and `Test-SfGitHubRestCall` refuses `.`
and `..`. Every label the merge command and the app write is a fixed factory
label, so the test now checks `.` and `..` only. No gap was left: no new item.

**Documents.** Changed: `docs/design.md` (section 5, The merge command),
`docs/architecture.md` (3.9 The merge command). Checked, no change:
`docs/user-guide.md`, `docs/agent-guide.md`, `docs/owner-actions.md`, the
schemas (what the owner sees and every document stay the same), and the
mermaid diagrams of `docs/design.md` (none shows who writes a label).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 14 (later): no cache, and the same reads again in each run; two writers of the status comment; CI does not run the guard's mutation list; `Get-SfNextStep` has 587 lines.
