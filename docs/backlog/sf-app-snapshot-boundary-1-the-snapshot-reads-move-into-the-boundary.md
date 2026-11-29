# SF-APP-SNAPSHOT-BOUNDARY-1: the snapshot tool reads GitHub through the boundary folder

**OPEN.** Filed 2026-11-29 by SF-APP-1. Kind: code.

> **Open board** | Open work | 30 | **SF-APP-SNAPSHOT-BOUNDARY-1** | **The app snapshot reads are in the boundary folder, but one GitHub answer shape is not measured and the tool's tests still replace gh** |

**SF-APP-LOCAL-1 (2026-11-29) moved the reads.** Start-SfApp builds the same
snapshot, so the reads now live in
`src/SoftwareFactory/Private/external/AppSnapshotGitHub.ps1`
(`Read-SfAppSnapshotReads`), with no change to the calls, and the tool calls
that function. What is left: the tool's tests still give a stand-in for `gh`
(now they test the boundary read through the tool), and the check runs fact
below is not measured: the `factory-sandbox` snapshot of 2026-11-29 had no
pull request that closes a job ticket. A Start-SfApp read of
`factory-sandbox` on 2026-11-29 was valid against `app-snapshot` (12 job
tickets, no failed read).

## What it is

CLAUDE.md hard rule 2: every external call lives in
`src/SoftwareFactory/Private/external/`. SF-APP-1 put the `gh api` calls of
`tools/Export-SfAppSnapshot.ps1` in the tool itself, because the boundary
folder belonged to the open bootstrap branch (SF-BOOTSTRAP-1) when SF-APP-1
was built. The Boundary gate reads `src/` only, so the gate does not see the
tool's calls. The tool's tests replace `gh` with a stand-in, so they reach no
service.

When SF-BOOTSTRAP-1 has merged, move each read into a boundary function:
the issues list, the comments of an issue, the pull requests list, the CI
result check runs of a commit, and a file from the default branch. Use the
boundary's own way to call `gh` and to read a failed call, if the bootstrap
built one (reuse, AGENTS.md section 2).

Measured 2026-11-29 in `factory-sandbox` (issue 17): a routine's comment has
`performed_via_github_app.slug` = `claude`, and `user.login` is the owner's
account. `Test-SfAppCoordinatorAuthor` reads the slug.

One fact the first sandbox run of the tool measures, then records here:

- That `gh api --paginate --slurp` gives the check runs of a commit as an
  array of page objects, each with a `check_runs` field, as the tool reads it.

## What it must prove

- The tool calls no `gh` itself: each read is a boundary function, and the
  tool's tests mock those functions, not `gh`.
- The fact above is measured in `factory-sandbox` and written here and
  in the code comments, with the date.
- The snapshot of `factory-sandbox` is valid against `app-snapshot`, and each
  status comment the coordinator wrote reads as ok.
