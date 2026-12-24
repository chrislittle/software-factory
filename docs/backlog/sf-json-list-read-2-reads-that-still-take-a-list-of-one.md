# SF-JSON-LIST-READ-2: some JSON reads outside the stored documents still take a list of one as the object in it

**OPEN.** Filed 2026-12-24 by SF-JSON-LIST-READ-1. Kind: code.

> **Open board** | Open work | 144 | **SF-JSON-LIST-READ-2** | **Two answers of GitHub, the cloud builder scripts, the single settings moves and the test time file still read a list of one as the object in it** |

## What it is

SF-JSON-LIST-READ-1 fixed each reader of a stored document. These reads parse
with no `-NoEnumerate` too, and a list with one object in it reads as that
object. Each was run on 2026-12-24, except where it says read in the code.
The first is the most important: the merge command then says that GitHub
merged the pull request, and moves the job ticket to Merged.

- `Invoke-SfGitHubMergeCall` (`Private/external/MergeCommandGitHub.ps1`): an
  HTTP 200 answer `[{"merged":true,"sha":"..."}]` gives the outcome merged.
  It must be not-known.
- `Get-SfCopilotAgentAssignResult` (`Private/workers/CopilotAgentStart.ps1`):
  an HTTP 201 answer with one issue in a list gives started. It must be
  not-known.
- The start, status and stop scripts of `claude-cloud-builder`
  (`Templates/bootstrap/work-types/`): an input in a list gives exit code 0,
  not 2. The factory refuses the result after that, because
  `ConvertFrom-SfWorkerScriptResult` refuses the input. A target keeps its old
  copy of a script until it gets a new one.
- `ConvertTo-SfSettingsVersion2` to `ConvertTo-SfSettingsVersion9`
  (`Private/bootstrap/BootstrapPlan.ps1`): each move from version 2 on takes
  the list (version 2 is read in the code). Only
  `ConvertTo-SfSettingsNewestVersion` calls them, and it refuses the list
  first.
- `Read-SfTestTimings` (`tools/Invoke-SfPesterParallel.ps1`) and
  `tools/Update-SfTestTimings.ps1`: the file of test times (read in the code).

No writer makes such a list. GitHub's documentation was not read for this
item: that GitHub never gives a list here is not verified.

## What it must prove

- A test for each read above: the object alone is read, and a list with that
  one object in it is refused or is not-known.
- The fix in each read, with a mutation check.
