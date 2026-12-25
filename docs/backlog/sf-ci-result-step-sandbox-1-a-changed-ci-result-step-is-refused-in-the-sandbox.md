# SF-CI-RESULT-STEP-SANDBOX-1: a changed CI result step is refused in the sandbox

**OPEN.** Filed 2026-12-24 by SF-CI-RESULT-STEP-1. Kind: sandbox run.

> **Open board** | Stage 1: pieces | 26 | **SF-CI-RESULT-STEP-SANDBOX-1** | **No real pull request has shown that the guard refuses a changed CI result job** |

## What it is

SF-CI-RESULT-STEP-1 made the guard refuse a merge when the `CI result` job at
the head commit is not the factory's own. Its tests use recorded and written
workflow texts. No pull request on GitHub has shown the refusal yet.

These facts are not verified, and the design says so (section 5, Merging):

- what GitHub does with a job name or a key that is there two times;
- which runner GitHub takes when a self-hosted runner has the label
  `ubuntu-latest`.

## What it must prove

- In `factory-sandbox`: a pull request changes the check of `CI result` to
  `exit 0`, and one of its test jobs fails. `CI result` passes on GitHub, and
  the guard refuses the merge and names the check step.
- In `factory-sandbox`: a pull request adds `env` at the top of the CI
  workflow. The guard refuses the merge and says to move each variable.
- In `factory-sandbox`: a pull request that does not change the CI workflow
  has no refusal from the CI result job.
