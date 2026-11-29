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

## What it must prove

- Each Copilot fact cites the GitHub documentation page and the date read, or
  is measured in `factory-sandbox`, or says it is not verified.
- A planted `.cjs` call and a planted external `<script src>` each fail the
  Boundary gate (tests, with a mutation each).
- A planted control character in a file with no extension and in a `.txt`
  file each fail SourceHygiene (tests, with a mutation each).