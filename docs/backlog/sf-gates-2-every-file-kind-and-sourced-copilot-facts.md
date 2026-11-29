# SF-GATES-2: the gates read every file kind, and the Copilot facts in the instructions tool have a source

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Open work | 10 | **SF-GATES-2** | **Some file kinds pass the gates unread, and three Copilot facts have no source** |

## What it is

The independent review of SF-SCAFFOLD-1 left these notes:

- `tools/Update-SfCopilotInstructions.ps1` states three Copilot behaviours
  with no source or date (hard rule 14): Copilot reads `.claude/skills`,
  Copilot code review reads a skill folder named `code-review`, and Copilot
  follows no link.
- The Boundary gate reads no `.cjs` file, and no `<script src>` or
  `<link href>` that loads from another host in an HTML page.
- The SourceHygiene gate skips files with no extension and `.txt` files.
- Git verbs that reach a remote are missing from both git checks:
  `git remote update`, `git submodule update --remote`, `fetch-pack`,
  `send-pack`, `archive --remote` (the re-review ran the first three).
- The guard list has `gh.exe` and `az.cmd` but not `git.exe`. The Boundary
  gate does not read `[Diagnostics.Process]::Start('gh', ...)` or
  `pwsh -c 'gh ...'`.
- The Boundary gate takes the first bare string after `Start-Process` as its
  target, so `Start-Process -ArgumentList push -FilePath git` is missed, and
  it reports every `Start-Process git`, local git included.
- `git -C:dir push` passes the guard (PowerShell splits `-C:` from `dir`);
  whether real git accepts `-C:` is not verified.

## What it must prove

- Each Copilot fact cites the GitHub documentation page and the date read, or
  is measured in `factory-sandbox`, or says it is not verified.
- A planted `.cjs` call and a planted external `<script src>` each fail the
  Boundary gate (tests, with a mutation each).
- Each missing git verb, `git.exe`, `Process.Start` and `pwsh -c` is found
  or blocked (tests, with a mutation each), and `Start-Process` reads its
  `-FilePath` parameter by name.
- A planted control character in a file with no extension and in a `.txt`
  file each fail SourceHygiene (tests, with a mutation each).