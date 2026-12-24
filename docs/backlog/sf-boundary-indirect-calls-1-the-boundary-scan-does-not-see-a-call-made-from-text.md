# SF-BOUNDARY-INDIRECT-CALLS-1: the boundary scan does not see a blocked command that text, an alias or reflection starts

**OPEN.** Filed 2026-12-24 by SF-BOUNDARY-PROCESS-SCAN-1. Kind: code, tests only.

> **Open board** | Open work | 144 | **SF-BOUNDARY-INDIRECT-CALLS-1** | **The boundary scan does not see a blocked command that text, an alias or reflection starts** |

## What is wrong

`tests/unit/Boundary.Tests.ps1` enforces CLAUDE.md hard rule 2 by reading
the code of `src/`. SF-BOUNDARY-PROCESS-SCAN-1 closed the .NET process types
and the call through a variable. These forms outside the boundary folders
still pass:

- a script block made from text: `[scriptblock]::Create('gh pr merge 1')`,
  `InvokeScript`, `AddScript`;
- C# code in `Add-Type`;
- a program that starts another one and is not in the `$starters` list of the
  scan (`env`, `sudo`, `cmd`, `sh` and `pwsh` are in it);
- an alias that the code makes for a blocked command (`Set-Alias x gh`);
- a blocked command with a module name in front of it
  (`Microsoft.PowerShell.Utility\Invoke-RestMethod`), or with a Windows folder
  when the scan runs on Linux;
- a type found by reflection, by a name that the code builds, or by its short
  name in a string (`'Process' -as [type]`), and the `Process` that
  `Get-Process` gives back;
- a variable that holds a script block and that a command writes again by its
  name (`Set-Variable run gh`, `Set-Item variable:run gh`, `-OutVariable run`);
- a script block that a function gives back and that calls `& $run`
  (`$run = { 1 }; $b = { & $run }; $b`): it runs later, where `$run` can be a
  variable of the caller;
- the words of git when they are run-time values (`git $verb`,
  `git remote $verb`, `git ('push', $name)`, `git @words`), a git command that
  starts another one (an alias of git, `git submodule foreach`,
  `git for-each-repo`, `git rebase --exec`, `git bisect run`), and a git command
  that another tool adds and the rule does not name (it names `git lfs`).
  `tests/unit/_ExternalGuard.ps1` holds the one rule, `Get-SfGitRemoteCall`, for
  the scan and for the external-call guard;
- `git --% push origin`: the scan and the external-call guard both pass it. A run
  on 2026-12-24 showed that `git --% ls-remote` of a local folder passes the
  guard.

SF-GATE-LIMITS-1 is the same kind of list for another gate, the one that
refuses a merge call in the coordinator.

## What it must prove

- A planted case for each form above: the scan finds it. Or a decision in this
  file that the form stays, with the reason.
- A planted case inside the boundary folder: the scan finds none.
- The repository check still passes, or each finding is moved into the
  boundary folder.
- A mutation check for each new rule of the scan.
- The header of the test file names only the forms that stay.
