# SF-BOUNDARY-PROCESS-SCAN-1: the boundary scan does not find a blocked command that a step starts through .NET or a variable

**OPEN.** Filed 2026-12-08 by SF-PC-TOOL-SIGNIN-1 (review note). Kind: code, tests only.

> **Open board** | Stage 1: pieces | 107 | **SF-BOUNDARY-PROCESS-SCAN-1** | **The boundary scan does not find gh, git, claude or another blocked command started through .NET or through a variable** |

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
