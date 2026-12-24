# SF-BOUNDARY-PROCESS-SCAN-1: the boundary scan does not find a blocked command that a step starts through .NET or a variable

**DONE 2026-12-24.** PR: fix/sf-boundary-process-scan-1-process-starts-are-found. Filed 2026-12-08 by SF-PC-TOOL-SIGNIN-1 (review note). Kind: code, tests only.

> **Open board** | Closed since this list was last checked | 1 | **SF-BOUNDARY-PROCESS-SCAN-1** | 2026-12-24. **The boundary scan finds a process started through .NET and a command that a variable names.** |

## What is wrong

`tests/unit/Boundary.Tests.ps1` enforces CLAUDE.md hard rule 2 by reading
the code of `src/`. It finds a blocked command called by its name, through
`Start-Process` and through `Invoke-Expression`. It does not find these
forms, for any blocked name:

- `[System.Diagnostics.Process]::Start('gh', ...)`;
- a `[System.Diagnostics.ProcessStartInfo]` with a blocked name as its file
  name;
- `& $variable`, where the variable holds a blocked name.

The independent review of SF-PC-TOOL-SIGNIN-1 planted
`[System.Diagnostics.Process]::Start('gh', ...)` in a step file on
2026-12-08, and the scan found 0 violations. A call in one of these forms
outside the boundary folders cannot be mocked, and the scan passes it. The
file's own header says that it cannot see a command named through a
variable. The two .NET forms are not named there.

## What to build

- Find a call of `Process.Start` and a new `ProcessStartInfo` outside the
  boundary folders. Either count each one, or count each one whose first
  argument is a string that names a blocked command.
- Decide what the scan does with `& $variable`, and write that decision in
  the file's header.

## What it must prove

- A planted case for each form above: the scan finds exactly 1 violation.
- A planted case inside the boundary folder: the scan finds none.
- The repository check still passes, or each finding is moved into the
  boundary folder.
- A mutation check for each new rule of the scan.

## Done (2026-12-24)

Only `tests/unit/Boundary.Tests.ps1` changed. No file in `src/` changed.

**What `src/` held before the change** (read through the parser):

- `Process` and `ProcessStartInfo`: used in the boundary folder only.
- `Start-Process`: one use, in the boundary folder. `New-Object` and
  `Invoke-Expression`: no use.
- `& $variable` outside the boundary folder: 615 calls. Each variable but
  one has exactly one write in its function, a literal script block. The one
  other is a `[scriptblock]` parameter (`WorkTypeScriptPlan.ps1`).
- `& (Get-Module SoftwareFactory) { ... }`: one call (`AppServerRequest.ps1`).
- `. $sfLoadFile.FullName`: one line, in the module loader.

**Decision 1: each use of the two .NET types counts,** whatever program it
names. The name of the program can come from a variable, a hashtable or a
`FileName` set later. A scan that counts only a blocked name passes those with
no word. The scan reads the type with and without `System.`, after
`using namespace`, with its assembly, in an array or a list, in a cast from a
hashtable, in `New-Object`, and as its full name in a string.

**Decision 2: a call through a variable counts unless the code shows that it
runs a script block.** The header of the test file lists the forms the scan
leaves alone. It proves a variable by its writes, in the way that
`tests/unit/_NoMergeCallGate.ps1` does. One named exception exists: the load
line of the module loader, in that file and as it is written. It runs the
files that the scan reads. A test fails when the loader does not have the
line once.

By the same decision, `Start-Process` counts when its first argument is a
run-time value, and `New-Object` when its type is not plain text. Each
`Invoke-Expression` counts, and each call of a program that starts another
program (`env`, `sudo`, `cmd`, `sh`, `Invoke-Item` and others). SF-GATES-2
reads `-FilePath` by its name.

**The repository check found no violation** in `src/` with the new rules.

**Tests.** 69 new tests: 52 planted calls that the scan must find, 12 planted
forms that it must leave alone, 3 forms inside the boundary folder, and 2 for
the module loader. 47 of the 52 planted calls were written before the code.
46 of them failed then with "but got 0". The scan already found the other one,
`gh` inside a script block that a variable holds. 5 planted calls came later,
2 of them from the mutation checks.

**Mutation checks.** 37 applied, 37 caught:

- M1 to M9, the types in code and in a string: the rule off, each type
  removed, each limit of the name removed, the name found inside a sentence.
- M10 to M13, a run-time value or a short type name in `New-Object`,
  `Invoke-Expression` and `Start-Process`; M34, each first argument is plain.
- M14, a run-time command name is skipped; M15 to M17, the loader exception
  in every file, for the whole loader, and removed.
- M18 to M20, a literal block refused, any brackets allowed, a module with any
  argument allowed.
- M21 to M33, M35 and M37, the proof of a variable: a scoped name, the scope
  of a write, a second write, a loop, `[ref]`, a parameter, the parameter's
  type, `+=`, a value that is no block, a write after the call, a write in a
  branch, the function around the call, a list write, the block of a
  parameter, and a type on the left side.
- M36, the boundary folder is read.

In the first run M19 and M37 survived, and M30 did not parse as meant. M19 and
M37 each have a planted case now, and all 37 ran again.

**Independent review of e8c48fc: FIX FIRST, 2 to fix, 5 notes.** The numbers
above are of that commit.

1. MUST FIX: a value joined to its parameter with a colon (`-FilePath:$tool`)
   was not read when a plain argument followed. Fixed: `Start-Process` and
   `New-Object` read it, and each `Invoke-Expression` counts. The verb of
   `git -C:dir push` was found already, and has a planted case now.
2. MUST FIX: more forms passed, and no list named them. Found now: `env`,
   `sudo`, `xargs`, another shell, `Invoke-Item`, `Invoke-CimMethod`, a COM
   object, `New-Object` with its type after another argument, `[psreference]`
   and a `data` section. Named in both lists: a variable that a command writes
   by its name, and a program that is not in the list of the scan.
3. Note: the finding did not say which form is accepted. It does now.
4. Note: a script block that is given back, not called, passes. Both lists
   name it now.
5. Note: the planted cases checked a count only. Each new case now checks
   which rule found it.
6. Note: other false alarms are in the safe direction. The header says so.
7. Note: an old sentence in SF-GATES-2. That branch changes it.

The fix round has 22 more tests. 20 of its 21 new planted calls failed before
the code; `git -C:dir push` was found already. The new trap kind is in the
review-traps skill. Mutation checks of the fix round: 24 applied, 24 caught.
17 break a new rule each, and 7 remove one program that has a planted case
from the list of programs that start another one. In the first run, the short
form of `-TypeName` survived; it has a case now. The other names of that list
have no planted case of their own.

**Left out:** SF-BOUNDARY-INDIRECT-CALLS-1 holds the forms that the scan still
does not see. A run on 2026-12-24 planted them, and the scan found none.
