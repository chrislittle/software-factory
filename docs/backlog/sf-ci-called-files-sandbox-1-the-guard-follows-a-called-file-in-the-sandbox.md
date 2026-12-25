# SF-CI-CALLED-FILES-SANDBOX-1: the guard refuses a called file with continue-on-error in the sandbox

**OPEN.** Filed 2026-12-25 by SF-CI-CALLED-FILES-1. Kind: sandbox run.

> **Open board** | Stage 1: pieces | 91 | **SF-CI-CALLED-FILES-SANDBOX-1** | **No real pull request has shown that the guard follows a reusable workflow or an action of the target** |

## What it is

SF-CI-CALLED-FILES-1 made the guard follow each file of the repository that
the CI workflow calls. Its tests use written texts and answers in GitHub's
documented form. No pull request on GitHub has shown the refusal yet.

These facts are not verified, and the design says so (section 5, Merging):

- what `needs.<job_id>.result` is in the CI workflow when a step or a job of
  a called file has `continue-on-error` and fails;
- what it is when a job of a called workflow does not run, because of its
  `if:`;
- which file GitHub takes when a folder has both `action.yml` and
  `action.yaml`;
- that GitHub runs a `$/` action with no checkout, from the commit of the
  run;
- that an action of another repository with a step `uses: ./<path>` runs the
  file of the target from the checked-out files, and what the result of the
  job is when that file has `continue-on-error`. The guard does not see this
  call.

## What it must prove

- In `factory-sandbox`: a pull request moves a test step to an action of the
  repository with `continue-on-error: true`, and the test fails. The guard
  refuses the merge and names the file and the step.
- A pull request that uses an action with `./` gets Not known. The same
  action with `$/` gets no refusal from this check.
- The same with a reusable workflow, named with `./` and with `$/`. The guard
  names the file and the job.
- A pull request with a called file that has no `continue-on-error` gets no
  refusal from this check.
- A measurement of each fact above, written into the design. If a job of a
  called workflow that did not run gives `success`, a new item says what the
  guard does about it.
- The time that the reads of the called files take in one merge proof.
