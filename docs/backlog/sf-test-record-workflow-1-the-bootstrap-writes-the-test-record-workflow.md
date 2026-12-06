# SF-TEST-RECORD-WORKFLOW-1: the bootstrap does not write the test record workflow into a target

**OPEN.** Filed 2026-12-05 by SF-TEST-RECORD-WRITER-1. Kind: code and CI template.

> **Open board** | Stage 1: pieces | 23 | **SF-TEST-RECORD-WORKFLOW-1** | **The bootstrap does not write the workflow that runs the new tests and posts the test record** |

## What is wrong

Design section 5, The test record, What writes it. SF-TEST-RECORD-WRITER-1
built the code of the test record workflow: `Invoke-SfTestRecordRun` (the
run job), `Publish-SfTestRecord` (the post job) and the coordinator's
dispatch. The workflow file itself, `.github/workflows/factory-test-record.yml`,
is not written, and the bootstrap does not put it into a target. So no
target can run the two test runs, and the coordinator's dispatch would find
no workflow.

## What to build

- The template of `factory-test-record.yml`, with:
  - the trigger `workflow_dispatch` only, with the inputs `job` and `head`;
  - `run-name: Test record: job <job>, commit <head>`, the name that
    `Get-SfTestRecordRunName` gives, so the coordinator finds the run;
  - the run job: `contents: read`, no secret, three checkouts (main at the
    run's commit, the merge base, the head commit), the merge base from git,
    and `Invoke-SfTestRecordRun` from the module copy of main;
  - the post job: no checkout of the job branch, the merge base from git
    again, the test run result from the run job, and `Publish-SfTestRecord`
    with the token of the test record GitHub App from its environment
    (SF-TEST-RECORD-APP-1);
  - every action pinned by its full commit SHA, with the version as a
    comment.
- The bootstrap writes the file for a new target and for a target that has
  a settings file, as it writes the CI workflow.
- The GitHub Actions coordinator's workflow (`factory-coordinator.yml`) has
  `actions: read` today. A workflow dispatch needs more: read GitHub's page
  for the permission it needs, and change the template with the test record
  workflow only. The cloud scheduled task coordinator's GitHub App needs
  the same check.

## What it must prove

- A test that the template's `run-name` and `Get-SfTestRecordRunName` give
  one name for the same job ticket and head commit.
- A test that the run job has no secret and only `contents: read`, and that
  the post job checks out no commit of the job branch.
- A test that the post job passes its own job ticket, head commit and merge
  base to `Publish-SfTestRecord`, never values read from the run job's
  result.
- A test that every action is pinned by a full commit SHA.
- A test that the coordinator's workflow has the permission that a dispatch
  needs only when the target has the test record workflow.
- A bootstrap test that writes the file, and a test that a second bootstrap
  leaves it as it is.
- One mutation for each rule, each caught.