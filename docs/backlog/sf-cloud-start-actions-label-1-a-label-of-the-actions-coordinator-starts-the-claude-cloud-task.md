# SF-CLOUD-START-ACTIONS-LABEL-1: a start label that the GitHub Actions coordinator writes starts the Claude cloud task of the worker

**DONE 2026-12-28.** PR: docs/sf-cloud-start-actions-label-1-the-probe-result. Filed 2026-12-16 by SF-FIRST-RUN-LIST-1. Kind: probe in the sandbox, then design.

> **Open board** | Closed since this list was last checked | 1 | **SF-CLOUD-START-ACTIONS-LABEL-1** | 2026-12-28. **A start label that GitHub Actions writes with its own token starts a Claude cloud task, measured in the public sandbox** |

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

## Done (2026-12-28)

**The result: a session started.** The owner said yes to the probe on
2026-12-28. It ran one time in `factory-sandbox-public`.

| Time (UTC) | What happened |
|---|---|
| 18:45:11 | A workflow added the label `start:builder` to a test issue with `GITHUB_TOKEN`. The label event has the actor `github-actions[bot]`. |
| 18:45:14 | The cloud scheduled task started a session. Its context names the event `issues.labeled` and the issue. |
| 18:45:29 | The session was ready, after the setup script of its environment. |
| 18:45:39 | The session posted its one comment. The comment has `performed_via_github_app` `claude`. |

So a session starts about 3 seconds after the label, and it works after about
18 seconds. The label event started one run, and no second run came.

**How it was done.** The task had the trigger of `src/routines/README.md`: the
event `issues.labeled` with the filter `issue.labels` in `start:builder`. Its
prompt only read the issue and its events, and posted one comment.

**Two differences from What to do:**

- The workflow started on a push to a temporary branch, not on
  `workflow_dispatch`. Nobody starts a GitHub Actions run by hand (AGENTS.md
  section 8), and the default branch of the sandbox did not change. The token
  and the actor are the same.
- The task ran in the owner's own cloud environment, not in "Default".

**What this does not show:** the real coordinator, the start record and the
command `Invoke-SfCloudWorkerStart` were not part of the probe. The first
end-to-end run shows them (SF-FLOWS-1).

**After the probe.** The temporary branch with its workflow, and the label, are
deleted. The test issue is closed. The cloud scheduled task is turned off. It is
not deleted, because the interface that made it has no delete action. The owner
can delete it on claude.ai.

Design section 7 has the result. SF-FIRST-RUN-LIST-1 has rank 12 as done. No code
changed, so no mutation check applies.
