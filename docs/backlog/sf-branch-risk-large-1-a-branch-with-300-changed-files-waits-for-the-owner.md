# SF-BRANCH-RISK-LARGE-1: a branch with 300 changed files or more waits for the owner, also when it is not risky

**OPEN.** Filed 2026-12-16 by SF-ROUTE-RISK-LABEL-1. Kind: code.

> **Open board** | Open work | 40 | **SF-BRANCH-RISK-LARGE-1** | **A branch with 300 changed files or more waits for the owner before its review, also when it is not risky** |

## What is wrong

The branch risk step (design section 5, The branch risk step) reads the
changed files of a job's branch from GitHub's compare of the default
branch's head with the head commit. The compare's documentation says that
the list "includes up to 300 changed files", and the answer has no count of
files (https://docs.github.com/en/rest/commits/commits, read 2026-12-16). So
the step reads a list of 300 files or more as Not known, and the job waits
for the owner at Building or at Review. That is safe (hard rule 13), but a
large job that changes no risky path still stops for the owner.

The merge proof reads the changed files of a pull request with
GET /repos/{owner}/{repo}/pulls/{pull_number}/files, every page, and checks
the count against the pull request's `changed_files`. That list goes to
3000 files (the documentation says so; not verified in the sandbox). A job
at Building has no pull request yet, unless a reviewer of the job reads
only a pull request.

## What it must prove

- A design decision: read the pull request's files when the job has an
  open pull request whose head is the head commit (with the count check of
  `ConvertTo-SfMergeProofChangedFile`), or open the draft pull request
  earlier, or keep the owner wait.
- A test: a branch with 300 to 3000 changed files on no risky path goes to
  its review with no owner wait, and one risky file among them still writes
  the risk label.
- A test: a list shorter than the pull request's count is Not known.
- A mutation of each rule.
