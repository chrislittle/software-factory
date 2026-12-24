# SF-TEST-RECORD-RUN-LIST-1: past 1,000 runs of the test record workflow, each ask for the test record run stops

**OPEN.** Filed 2026-12-05 by SF-TEST-RECORD-WRITER-1 (review finding). Kind: code.

> **Open board** | Stage 1: pieces | 83 | **SF-TEST-RECORD-RUN-LIST-1** | **Past 1,000 runs of the test record workflow, each ask for the test record run stops** |

## What is wrong

Design section 5, The test record step, Limits not built yet. The
coordinator finds the test record run in the list of the workflow's runs,
filtered by event and branch (`TestRecordGitHub.ps1`). GitHub gives "up to
1,000 results" for a list with those filters
(https://docs.github.com/en/rest/actions/workflow-runs, read 2026-12-05).
The list reader (`Get-SfMergeProofList`) throws when the count of items is
not `total_count`. Whether GitHub caps `total_count` at 1,000 is not
verified. If it does not, each `ask-test-run` throws past 1,000 runs, and
each job at that step waits for the owner. If it does, the list can leave
out the run of the job.

## What to build

- Find the run for one job ticket and head commit without the list of all
  runs. The review proposed the run id (`workflow_run_id`) from the answer
  to the dispatch, and reported that GitHub's dispatch page shows it
  (read 2026-12-05). Read the page again, with its date, before you build
  on it.
- If no such answer exists, a narrower filter that stays below the limit
  (for example `head_sha` of the default branch commit, or `created`), with
  its source.
- The step stays idempotent: a run that is asked twice sends one dispatch.

**The decider workflow has the same limit** (SF-DECIDER-FIRE-1, 2026-12-24).
`Read-SfDeciderWorkflowRuns` (`DeciderGitHub.ps1`) reads the list of runs of
`factory-decider.yml` in the same way, with one run for each question. Past
the limit, each read at To sort is a failed read. Fix both with one rule.

## What it must prove

- The same tests for the question to the decider: with more than 1,000 runs
  on the list, a question whose run is there gets no second dispatch.

- A test with more than 1,000 runs on the list: the ask finds the run of the
  job, or sends one dispatch, and never throws.
- A test that a second ask for the same head commit sends no second
  dispatch.
- One mutation for each rule, each caught.
