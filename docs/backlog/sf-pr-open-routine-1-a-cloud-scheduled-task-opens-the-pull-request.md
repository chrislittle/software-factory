# SF-PR-OPEN-ROUTINE-1: prove that the coordinator cloud scheduled task opens a job's pull request in factory-sandbox

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-2. Kind: probe.

> **Open board** | Stage 1: pieces | 74 | **SF-PR-OPEN-ROUTINE-1** | **Nobody has measured that the cloud scheduled task can open a job's pull request: its proxy may refuse the write** |

## What it is

SF-COORDINATOR-2 built the open-pull-request action: one POST to
`repos/<owner>/<repo>/pulls` through the boundary (design section 5, How the
coordinator opens the pull request). The build measured the call from the
owner's PC in `factory-sandbox` on 2026-11-29 (pull request 43): GitHub
opened the pull request, and refused a second one with HTTP 422.

Nobody has run it from a Claude Code cloud scheduled task (formerly
routine). The cloud proxy refuses writes to git references and refuses
GraphQL (design section 5). Whether it lets this POST through is not
measured. If it refuses, a job whose review says SHIP and that has no pull
request waits for the owner at CI with "The coordinator could not open the
pull request."

Since 2026-12-31 the session of the last reviewer opens the pull request
(SF-CI-AFTER-REVIEW-1; design section 14.5). On this host the coordinator opens
it when that session did not, and it can also come first: both use one rule, and
GitHub refuses a second pull request.

The sandbox coordinator copy in `factory-sandbox-new` was old on
2026-11-29, so SF-COORDINATOR-2 did not run it there. The copy must be
brought up to main first.

## What it must prove

- In `factory-sandbox`: a job ticket at Review with a SHIP verdict on its
  head and no pull request. One cloud scheduled task run opens exactly one
  pull request from `factory/job-<n>` to the default branch, with
  `Closes #<n>`, and the job's labels and status comment show CI.
- A second run opens no second pull request.
- If the proxy refuses the POST: the HTTP status is recorded in design
  section 5, and the job waits for the owner with the reason above.
