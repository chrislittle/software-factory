# SF-PC-WORKER-PATH-1: a long worker folder path stops the clone on Windows, and the report does not say why

**DONE 2026-12-08.** PR: fix/sf-pc-worker-path-1-short-worker-folder. Filed 2026-12-05 by SF-PC-WORKER-SANDBOX-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-WORKER-PATH-1** | 2026-12-08. **Each PC worker folder has a short name of fixed length, a path that is too long posts no claim, and a failed clone gives the reason of git** |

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

## Done (2026-12-08)

What changed:

- `Get-SfPcWorkerFolder` gives `<root>/<job folder>/<kind>-<round>-<worker>`.
  The job folder is 12 hex characters of the SHA-256 hash of the repository
  (lower case) and the job. The worker part is 8 hex characters of the hash
  of the work type, the kind, the round and the start commit. The part after
  the root is at most 42 characters, for any owner, repository or work type
  name. It refuses a kind or a round that a start record cannot have, so the
  fixed length holds.
- The command computes the folder before the claim. The status and the stop
  script get the same folder, because the name comes from the same fields.
- `Write-SfPcWorkerFolderFile` writes `worker-folder.json` (repository, job,
  work type, kind, round, start commit, start record id) into the folder
  before the clone. No code reads it: it is for a person.
- `Get-SfPcWorkerPathProblem`: before the claim, a clone path over 160
  characters (`Get-SfPcWorkerLimits` ClonePathChars) posts no claim. The line
  of the worker gives both lengths and says to set `SF_PC_WORKER_ROOT` to a
  shorter full path. The limit of git is not measured: 221 failed, and 160
  leaves room for the files of the target.
- `Copy-SfPcRepository` keeps the error text of git: a new boundary function
  `Invoke-SfPcCloneProcess` reads the standard error (at most 8000
  characters, a read of at most 5 seconds after the exit). The exception
  data holds `GitError` or `TimedOut`.
- `Get-SfPcCloneFailureWords` gives the reason in the line of the worker:
  "git refused the clone: the folder path is too long." when git says
  "'$GIT_DIR' too big" (measured); "a path in the clone is too long" when
  git says that a file name or a path is too long (changed after the
  review, below); else the first line of the git error in quotes, with no control or format
  characters, no double quotes, and at most 200 characters; a time limit;
  or that git did not run. The text is shown, never obeyed.
- A folder that the command cannot make has its own line, apart from a
  clone that fails.
- `docs/design.md` section 7 describes the folder, the path check and the
  reason.

Tests: `tests/unit/PcWorkerFolder.Tests.ps1` (new, 36 tests: the fixed
length for long names, a different folder for each field, the path limit at
160 and 161, the words, the boundary with a mocked runner, and the runner
with a real child pwsh for the error text, the cap and the time limit).
`tests/unit/PcWorkerStart.Tests.ps1`: 6 new tests (the reason of git in the
line for three failures, a long root that posts no claim and clones nothing,
the names file before the clone, the status script in the folder of the
start).

Mutation checks: 30 applied, 30 caught. Each was one change, run against its
test file, and restored: the work type, the job, the commit or the lower case
left out of the hashes; the full names in the path; no kind check; no round
check (upper and lower); the limit off by one; the folder length in place of
the clone length; the limit at 260; no '$GIT_DIR' match; no file name or path
match; no control character strip; no quote replace; no cut at 200; no time
limit words; no empty text words; no "git did not run" words; the boundary
drops GitError; the boundary drops TimedOut; the boundary does not throw on a
failed exit; the runner drops the error text; the runner says not timed out;
the runner has no cap; the run has no path check before the claim; the run
drops the clone words; the run writes no names file; the names file has a
wrong repository; the names file has no start record id.

Found on the way: a worker that an older module started is in a folder with
the old name. After the update, its status script finds no worker in the new
folder, and the command writes the end record failed. The PC command has run
only in `factory-sandbox`, and that worker ended (SF-PC-WORKER-SANDBOX-1).
A worker that runs while the module changes its folder names is filed as
SF-PC-WORKER-FOLDER-MOVE-1.

Independent review of 0bb1483 (2026-12-08), and what was done with each
point:

- Must fix: when a process that git started held the error pipe open, the
  runner gave an empty error text, and the line said "git gave no error
  text". That was false: git had written its reason. The runner now reads
  the error text line by line while git runs. It keeps the lines it read,
  and waits at most 5 seconds after the exit for the end of the pipe.
  `ErrorRead` (`GitErrorRead` in the exception data) says whether the read
  reached the end. No text from a read that did not end, or with no word on
  the read, says "Not known: the command could not read the error text of
  git." A new test runs a real child pwsh that writes its reason, starts a
  process that holds the pipe open, and ends with exit code 3. The runner
  gives the reason and `ErrorRead` false in about 5 seconds.
- "Filename too long" or "Path too long" is about a path in the clone, not
  the worker folder. The line now says "a path in the clone is too long".
  The folder sentence stays for the measured "'$GIT_DIR' too big". Both
  say to set `SF_PC_WORKER_ROOT` to a shorter full path.
- The test parameter `p` in `PcWorkerFolder.Tests.ps1` is now `repoName`.
- The test "the status script of a started worker runs in the folder of
  its start" now checks the short folder shape. Against the old folder
  function (with the path check off, so the claim is posted) it fails.
- Note: a clone that works can also wait up to 5 seconds for the end of the
  error pipe, when a process that git started holds it open. The help of
  `Invoke-SfPcCloneProcess` and design section 7 say so.

Mutation checks of the review fixes: 8 applied, 8 caught. The old runner
(read to the end) and a runner that always says the read ended are caught
by the held-open test. The boundary dropping `GitErrorRead`, a missing read
word counted as read, no Not known for an unread text, a path in the clone
said as the folder, and no advice for '$GIT_DIR' are each caught by the
word or boundary tests. The old folder name is caught by the status test.
Still to measure: a run in `factory-sandbox` on Windows with the default
root that clones and starts the worker. It is not done in this branch. It is
now a line of "What it must prove" of SF-PC-WORKER-SANDBOX-1.