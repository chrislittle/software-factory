# SF-PC-WORKER-PATH-1: a long worker folder path stops the clone on Windows, and the report does not say why

**OPEN.** Filed 2026-12-05 by SF-PC-WORKER-SANDBOX-1. Kind: code.

> **Open board** | Stage 1: pieces | 104 | **SF-PC-WORKER-PATH-1** | **On Windows, git cannot clone into a worker folder with a long path, and the PC command says only that the clone failed** |

## What is wrong

Measured on Windows 11 on 2026-12-05 (SF-PC-WORKER-SANDBOX-1). The first
run of the PC command had `SF_PC_WORKER_ROOT` in a deep temporary folder.
The worker folder path was 215 characters long, before `\clone`. The
command posted its claim, and then its report said only:

```
Issue 41, builder, round 1: Not known: the command could not clone the default branch. It wrote no end record. The next run reads the worker as not running.
```

The same clone by hand into the same folder gave:

```
fatal: '$GIT_DIR' too big
fatal: remote helper 'https' aborted session
```

The same clone into a short folder worked. So git on this PC refuses a
repository folder with a long path. Its limit is not measured. The
`core.longpaths` setting of git was not set on this PC.

Two parts of the factory make this worse:

- `Get-SfPcWorkerFolder` names each worker folder
  `<owner>/<repository>/job-<n>/<work type>-<kind>-round-<r>-<commit>`.
  The last part alone is about 50 characters. With the default root under
  local application data, the path to `clone` is about 150 characters
  before any file of the target. A target with deep file paths, or a long
  owner, repository or user name, can pass the limit.
- `Copy-SfPcRepository` drops the error text of git. The report gives no
  reason, so the owner cannot act.

A claim was posted before the clone failed. The next run after the grace
time reads the worker as not running and writes the end record `failed`,
so the job loses a round.

## What to build

- A shorter worker folder: for example `<root>/<a short hash of the
  repository and the job>/<kind>-<round>`, with the full names in a file in
  the folder. Keep the status and stop scripts able to find the folder.
- The clone error: the report says "git refused the clone: the folder path
  is too long" when git says so, and keeps the first line of the git error
  for other failures. The error is text from a tool: it is shown, never
  obeyed.
- Check the path length before the claim, where it can be checked: a path
  that is too long posts no claim.

## What it must prove

- A test: the worker folder of a long owner, repository and work type name
  stays under a fixed length.
- A test with the boundary mocked: a clone that fails gives a report line
  with the git reason.
- A mutation check for each rule.
- In `factory-sandbox` on Windows: a run with the default root clones and
  starts the worker.
