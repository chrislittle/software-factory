# SF-CLOUD-START-ACTIONS-LABEL-1: a start label that the GitHub Actions coordinator writes starts the Claude cloud task of the worker

**OPEN.** Filed 2026-12-16 by SF-FIRST-RUN-LIST-1. Kind: probe in the sandbox, then design.

> **Open board** | Stage 1: pieces | 12 | **SF-CLOUD-START-ACTIONS-LABEL-1** | **No run shows that a start label of the GitHub Actions coordinator starts a Claude cloud worker** |

## What is wrong

The first end-to-end run uses the GitHub Actions coordinator and Claude
cloud workers (SF-FIRST-RUN-LIST-1). A Claude cloud worker is a cloud
scheduled task. Its GitHub trigger starts a session on the issue action
`labeled`, with the filter "issue labels include `start:<kind>`"
(`src/routines/README.md`; design section 7, How a worker starts).

The coordinator writes the label `start:<kind>` after the start record
(`Get-SfWorkerStartLabel`, `src/SoftwareFactory/Private/workers/CloudWorkerStart.ps1`).
On the GitHub Actions host, the coordinator writes with `GITHUB_TOKEN`, so
the label event carries `github-actions[bot]` (design section 14.5).

These facts are known:

- One label event started one run of the cloud task. The run in
  `factory-sandbox` on 2026-12-04 measured it (SF-WORKER-START-CLOUD-1).
  The label then came from the owner's account.
- An event that `GITHUB_TOKEN` makes starts no new workflow run
  (https://docs.github.com/en/actions/concepts/security/github_token, read
  2026-12-14; design section 7). That rule is for workflow runs.

Not verified: whether the GitHub trigger of a cloud scheduled task starts a
session on a label event from `github-actions[bot]`. No page that the
factory read says it. If it does not, no builder and no reviewer of the
first run starts, and the job waits at Building with no end.

## What to do

- In `factory-sandbox-public`, make one cloud scheduled task with the
  trigger of `src/routines/README.md` and a prompt that only reads the job
  ticket and posts one comment. The owner says yes to the probe first
  (CLAUDE.md hard rule 7).
- A workflow on `workflow_dispatch` adds the label `start:builder` to a
  test issue with `GITHUB_TOKEN`.
- Record whether a session starts, and in how many minutes.
- Remove the task and the test workflow after the probe.

## What it must prove

- The result of the probe, written here and in design section 7 with the
  date: a session started, no session started, or Not known.
- If no session starts: design section 7 names the way the GitHub Actions
  coordinator starts a Claude cloud worker instead, for example the API
  trigger of the task, and SF-FIRST-RUN-LIST-1 gets the item that builds it.
- The probe leaves no task, workflow or label behind in the sandbox.
