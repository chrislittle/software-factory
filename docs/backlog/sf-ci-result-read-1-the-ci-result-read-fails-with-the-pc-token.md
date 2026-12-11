# SF-CI-RESULT-READ-1: the factory reads CI result through check runs, which the PC's token with no admin rights cannot read

**DONE 2026-12-11.** PR: feat/sf-ci-result-read-1-jobs. Filed 2026-12-11 by SF-WORKER-ADMIN-TOKEN-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-RESULT-READ-1** | 2026-12-11. **The guard, the coordinator and the app read CI result from the jobs of the workflow runs, which the PC's token can read** |

## What it is

The PC's `gh` now uses a fine-grained personal access token with no admin
rights (SF-WORKER-ADMIN-TOKEN-1, design section 5, The worker's token on
the PC). GitHub refuses `commits/{sha}/check-runs` to that token: 403,
"Resource not accessible by personal access token", and the header names
Checks, read, which a fine-grained token cannot have (measured 2026-12-11).

The factory reads `CI result` that way in three places:
`MergeProofGitHub.ps1` (the guard's proof), `CoordinatorGitHub.ps1` and
`AppSnapshotGitHub.ps1`. A failed read is a wait, so no job merges without
proof, but no job merges at all from the PC.

The same token reads `actions/runs?head_sha=` and the jobs of a run with
Actions, read. The jobs list has the job `CI result`, its conclusion and its
head commit (measured 2026-12-11 on the sandbox).

## What it must prove

- The guard's proof, the coordinator and the app read `CI result` from the
  jobs of the workflow runs of the exact commit. Each rule that the check
  run read held (the exact commit, a run on that commit, a failed read is
  unknown) holds for the new read, with Pester and node tests and a
  mutation check for each.
- A job name `CI result` in a workflow that a builder pushed cannot pass as
  the proof. The check run read has the same question; the new read
  answers it with a test.
- A sandbox run on the PC with the new token reads `CI result` as passed
  on a green commit.

## Done (2026-12-11)

**What changed.**

- Design first: design section 5 has a new part, How the factory reads CI
  result. It holds the two calls, the rules, why, and the sources
  (docs.github.com/en/rest/actions/workflow-jobs, read 2026-12-11, and the
  sandbox record of 2026-12-11). The merging bullet, the merge proof
  bullet, the coordinator read, the merge command and the failed-read list
  name the new read.
- One reader, `Get-SfCiResultJobList` (New-SfMergeProof.ps1), reads the
  workflow runs of a commit (`actions/runs?head_sha=`) and the jobs of each
  run (`actions/runs/{id}/jobs?filter=latest`). The merge proof, the
  coordinator's job reader and the app snapshot all read through it.
- A job counts only when its run id, its commit and its attempt are those
  of its run. A run with no jobs list, a job of another run, commit or
  attempt, and a run id or attempt that is not a whole number make the whole
  read null (Not known). A part is never the whole.
- Merge proof schema v4 -> v5: a CI result run has no GitHub App field. Only
  GitHub Actions makes a job. The guard knows only version 5. Entry in
  docs/schema-changes.md.
- The guard keeps every CI rule: the exact commit, only the CI workflow file
  of main, every workflow run of the CI workflow passed, Not known for a
  run that does not say its workflow file.
- The boundary (MergeProofGitHub.ps1, CoordinatorGitHub.ps1,
  AppSnapshotGitHub.ps1) reads every page, and puts a run id in a path only
  when it is a whole number.
- **Behaviour change:** the coordinator now gives the step table the event of
  each CI result run (push or pull_request), where the check run gave none.
  The step table then prefers the link of the pull_request run.
- The app snapshot schema did not change: a job IS the check run of that
  job (same id, measured). Its reads key in the code is now `ciResultRuns`.
- The test record `tests/fixtures/merge-proof/sandbox-pr16.json` holds the
  jobs lists of the three runs, recorded on the sandbox (owner handle
  replaced).

**Tests.** Guard (336), MergeProof (262), MergeCommand (108), JobReader (102),
Coordinator (448, the model of GitHub now serves workflow runs and jobs),
AppSnapshot (54), AppServer. New cases: a builder-added workflow with a job
named CI result is refused; a re-run at attempt 2 is allowed; two runs that
disagree; a failed workflow run with a passed job; every binding mismatch;
filter=latest on every jobs read; no check-runs call anywhere; a failed jobs
read is a failed read in the app; no CI result job yet is an empty list.
Full suite after main was merged in: 4563 passed, 0 failed, 1 skipped (one earlier run stopped in PSScriptAnalyzer with a null reference, the known stop of SF-PC-BUILDER-GH-DENIED-1; a new process passed). Node tests: 9 files passed.

**Mutation checks.** 21 applied, 18 caught, 3 equivalent.

- Caught: M1 job run id binding, M2 job commit binding, M3 job attempt
  binding, M4 a run with no jobs list (after the fix below), M5 only jobs
  named CI result, M6 run id and attempt whole numbers, M7 filter=latest in
  the merge proof and the coordinator, M8 the jobs list read whole, M10 the
  guard counts only the CI workflow, M11 the guard needs the workflow file
  said, M12 the guard knows only version 5, M13 the coordinator gives the
  run event, M16 the app: a job with no link, M17 the app: a failed jobs
  read, M18 the app: filter=latest, M19 the coordinator reads the jobs, M20
  a run id goes into a path only as a number (after a new test), M21 the
  app: no CI result job yet is an empty list.
- Equivalent, each with the reason: M9 (read jobs when the runs read failed)
  gives null anyway, because the jobs read throws on a missing list and the
  throw is a null answer. M14 (the coordinator read that is not a hashtable)
  gives the same read error, because the reader then gets null lists. M15
  (the app: a null list) is still Not known, because the link check also
  counts a null entry as a job with no link.

**Found on the way.** Mutation M4 survived first. The cause was a real
defect in the new app code: `$x = if (...) { @() }` gives `$null`, so a head
whose CI result job was not listed yet showed as "cannot read". Fixed, with a
test. Mutation M20 survived first: no test gave a run id as text. A test now
proves that such an id never goes into a path.

**Left, each its own item.**

- SF-CI-RESULT-READ-SANDBOX-1: no run with the PC's fine-grained token read
  CI result end to end yet (`gh` on the PC uses the owner's OAuth token now).
  This is the third bullet of What it must prove.
- SF-APP-CI-READ-WORDS-1: in the app's read, a jobs page with no `jobs`
  field reads as no CI result job, not as a failed read; and the app
  snapshot schema still calls the run a check run (found by the review).
- Notes added to SF-ACTIONS-HOST-MERGE-1 (the workflow token needs no
  `checks: read`; `actions: read` not measured), SF-CI-CHECKRUN-PROBE-1 (does
  a jobs list show a Checks-API check run), SF-MAIN-NO-RUN-WAIT-1 (when the
  jobs list first shows CI result) and SF-GUARD-READ-COST-1 (19 reads, not
  18).