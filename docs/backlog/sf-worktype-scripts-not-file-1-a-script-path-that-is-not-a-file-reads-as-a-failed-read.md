# SF-WORKTYPE-SCRIPTS-NOT-FILE-1: a script path that GitHub gives as no file counts as a failed read, and the owner reads "Look at Connections"

**OPEN.** Filed 2026-12-16 by SF-WORKTYPE-SCRIPTS-GATE-1 (review). Kind: code.

> **Open board** | Open work | 76 | **SF-WORKTYPE-SCRIPTS-NOT-FILE-1** | **A script path that is a folder makes the scripts check fail 3 runs in a row, and the reason names no path** |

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
answer for those is not verified here. After 3 runs in a row the job
waits for the owner with "Not known: the coordinator could not read the
scripts of the work type in 3 runs in a row." The user guide row for that
wait says "Look at Connections". But GitHub did answer, and the reason
names no path, so the owner cannot find the cause.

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
