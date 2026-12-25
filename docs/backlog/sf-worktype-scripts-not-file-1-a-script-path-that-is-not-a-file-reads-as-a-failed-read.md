# SF-WORKTYPE-SCRIPTS-NOT-FILE-1: a script path that GitHub gives as no file counts as a failed read, and the reason says that the job goes on by itself

**OPEN.** Filed 2026-12-16 by SF-WORKTYPE-SCRIPTS-GATE-1 (review). Kind: code.

> **Open board** | Open work | 76 | **SF-WORKTYPE-SCRIPTS-NOT-FILE-1** | **A script path that is a folder stops the job for good, and the reason says that the job goes on by itself** |

## What it is

The coordinator's scripts check before a worker start
(SF-WORKTYPE-SCRIPTS-GATE-1; design section 5, The scripts check before a
worker start) reads each script with `Get-SfMergeProofFile`. That read
throws when GitHub's answer is not one file in base64
(`MergeProofGitHub.ps1`, "GitHub did not give <path> as a file in
base64."). `Resolve-SfCoordinatorScriptStep` (`CoordinatorRun.ps1`) puts
every throw into one failed read.

So a script path that names a folder makes the check a failed read on
every run. A symlink, or a file over 1 MB, may do the same: GitHub's
answer for those is not verified here.

Since SF-READ-WAIT-TIME-1, failed reads never make the job wait for the
owner. After 2 hours and 3 runs in a row the status comment gets the read wait
mark (design section 14.1). The reason says "Not known: the coordinator could
not read the scripts of the work type.", and that the job goes on by itself
when GitHub answers. The app shows the job in Problems and in the job panel,
not in Your actions.

For this cause the reason is wrong. GitHub did answer, the cause does not end
by itself, and the job never goes on until somebody corrects the path. The
reason names no path, so the owner cannot find the cause, and Your actions
does not ask for anything. That is why this item stays needed.

## What it must prove

- A test with the model of GitHub in `Coordinator.Tests.ps1`: a script
  path that GitHub answers as a folder (a list, or `type` = `dir`) makes
  the job wait for the owner in the first run. The reason names the work
  type, the script and its path, and says that the path is not a file.
- A read that GitHub does not answer (HTTP 500, no answer) stays a failed
  read, never "not a file": the existing failed-read tests still pass.
- What GitHub gives for a symlink and for a file over 1 MB is measured in
  `factory-sandbox`, with the date, or the item says it is not verified.
- The user guide row for the new reason says what the owner does.
- A mutation check for each new rule.
