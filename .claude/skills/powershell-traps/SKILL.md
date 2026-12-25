---
name: powershell-traps
description: PowerShell 7 traps that broke an earlier project with no clear error - read-only automatic variables, `?` after a variable in a string, `$p` beside Invoke-Pester, names that ignore case, scriptblock scope, .NET file calls with a relative path, and backtick escapes. Use when you write or review any .ps1 or .psm1 file (src/SoftwareFactory, tools, tests) or a script that edits files.
---

# PowerShell traps

AGENTS.md section 1 already lists two: names ignore case (`$job` IS `$Job`),
and a backslash or a backtick escape through a shell becomes a control
character.

- **NEVER ASSIGN `$home`, `$host`, `$pwd`, `$args`, `$input`, `$pid`, or
  `$IsLinux` / `$IsWindows` / `$IsMacOS` / `$IsCoreCLR`.** They are read-only
  automatic variables. `$script:home = ...` in a Pester file kills the WHOLE
  FILE with "Cannot overwrite variable HOME", a message that names nothing in
  your test. Worse, an assignment to `$pid` failed, the script CONTINUED, and
  the `if ($pid)` after it was false: a read-only automatic does not stop a
  script; it makes the next line lie. Use `$root`, `$jobId`, anything the
  shell does not own.
- **NEVER PUT `?` STRAIGHT AFTER A VARIABLE IN A STRING; WRITE `${name}?`.**
  PowerShell 7 reads `"$Repo?per_page=100"` as one empty variable
  `$Repo?per_page`, and the call goes to the wrong URL with no error.
- **NEVER NAME A PATH VARIABLE `$p` IN A SCRIPT THAT CALLS `Invoke-Pester`.**
  Pester's own script uses `$p`, and calling `Invoke-Pester` in the same scope
  reassigns it to Pester's module path. A later write through `$p` writes over
  Pester itself, and every later run dies inside Pester with an error that
  says nothing about the cause. Use `$file`, `$scriptPath`.
- **A scriptblock passed to a helper runs in the helper's scope.** Inside it,
  `$name`, `$result` or any name the helper holds is the helper's own variable,
  not yours. Name your variables so they cannot meet the helper's
  (`$jobName`, not `$name`).
- **.NET file calls need an ABSOLUTE path.** `[IO.File]::WriteAllText('tests/x.ps1', ...)`
  resolves against `[Environment]::CurrentDirectory`, which stays at the
  session's start folder whatever `Set-Location` says. Build the path with
  `Join-Path $root $rel`.
- **A backtick before a letter in a double-quoted string is an escape.**
  `` `a `` is the bell, `` `b `` backspace, `` `v `` vertical tab, `` `0 `` null.
  Writing a command name in backticks inside a double-quoted message puts a
  control character in front of it. `SourceHygiene.Tests.ps1` fails on one.
- **Never name a helper `R`** (the Invoke-History alias), or a function with
  the name of a built-in alias (rd, rm, del, ri, sc, mv): the alias runs.
- A script that uses pwsh-only syntax (4-argument `Join-Path`,
  `ConvertFrom-Json -AsHashtable`) starts with `#Requires -Version 7`.
- **`$null` to a .NET string parameter arrives as an empty string.**
  `[Environment]::SetEnvironmentVariable($name, $null)` set the variable to
  empty on Windows, and `GetEnvironmentVariables()` still listed it
  (SF-PC-WORKER-CLEAN-ENV-1, measured 2026-12-08). Pass
  `[NullString]::Value` to remove a variable.
- **Never read `.Keys`, `.Values` or `.Count` on a table whose keys come from
  outside** (file paths, labels, logins). PowerShell gives the ENTRY of that
  name when there is one: a repository with a root file named `Keys` made
  `$table.Keys` that one entry (SF-BOOTSTRAP-VOUCH-2, measured 2026-12-24).
  Use `$table.get_Keys()`, `get_Values()` and `get_Count()`. `@{}` also
  ignores case, so two paths that differ only in case become one entry: use
  `[hashtable]::new([System.StringComparer]::Ordinal)`.
- A `[string]` parameter turns `$null` into an empty string, so a compare with
  `$null` inside the function never matches. Use a null-safe check.
- **`-ceq` IS NOT EXACT.** It compares by culture rules, and those ignore some
  characters that nobody sees: `success` with U+200B or U+00AD in it `-ceq
  'success'` is True. The same goes for `-cne`, `-cin`, `-ccontains`, `switch`,
  `-eq ''` and `StartsWith('x')` with no comparison type (measured 2026-12-24,
  PowerShell 7.5.4 on Linux). For text from outside, use `-cmatch '^word\z'`
  (`\z`, because `$` also matches before a last line break), or give the .NET
  method `[System.StringComparison]::Ordinal`.
- `@(Get-Something).Count` counts one summary object as 1. When a function
  returns a summary, count its named collections.
- **The error text of a child `pwsh` is cut into lines at the width of the
  terminal.** A test that matches a sentence in it passes with no terminal and
  fails in one. Make the child print `$_.Exception.Message`, and run the file
  once in a terminal of 120 columns.
- A native command's failure does not throw. Check `$LASTEXITCODE` after
  every `gh`, `git` or `az` call, and never end a call with `2>&1 | Out-Null`
  without checking it.
- **In a session with `$PSNativeCommandUseErrorActionPreference = $true`, a
  non-zero exit code DOES throw** when `$ErrorActionPreference` is `Stop`. The
  caller's setting reaches your script, so a line that gives an exit code a
  meaning never runs: a green run of one test file failed so
  (SF-TEST-ONE-FILE-PROMPT-1). Make the call inside
  `& { $PSNativeCommandUseErrorActionPreference = $false; & tool }`. The
  caller keeps its setting, and `$LASTEXITCODE` is still set.
