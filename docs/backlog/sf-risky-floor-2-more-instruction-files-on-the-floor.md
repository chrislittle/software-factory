# SF-RISKY-FLOOR-2: some files that steer an agent are not on the floor of risky paths

**OPEN.** Filed 2026-11-30 by SF-RISKY-FLOOR-1 (review). Kind: code.

> **Open board** | Open work | 97 | **SF-RISKY-FLOOR-2** | **A change to some files that steer an agent needs no security pass: other tools' rule files, MCP settings, and files that a rule file imports** |

## What is wrong

SF-RISKY-FLOOR-1 put CLAUDE.md, AGENTS.md, CONTRIBUTING.md, `.claude/**`,
`.github/**` and `.factory/**` on the floor of risky paths. Its review found
files of the same kind that are not on the floor:

- files that a rule file imports (for example `@docs/x.md` in CLAUDE.md),
  and the files that reviewer.md tells the reviewer to read;
- other tools' rule and settings files: `CLAUDE.local.md`, `GEMINI.md`,
  `.cursor/**`, and a root `.mcp.json`.

A branch that changes one of these can change what a reviewer obeys, and no
security pass is needed. This is traced, not run. Whether Claude Code loads
`.mcp.json` or a nested `.claude/` folder in a reviewer started without a
person is not verified.

SF-REVIEWER-RULES-FROM-MAIN-1 closes the import case once reviewers read
their rules from main.

## What it must prove

- A design decision: which more names go on the floor (at least
  `CLAUDE.local.md`, `**/CLAUDE.local.md`, `GEMINI.md`, `.cursor/**`,
  `.mcp.json`), and whether imported files are covered by
  SF-REVIEWER-RULES-FROM-MAIN-1 instead.
- A guard test for each new name with no security pass, and a mutation for
  each.
- The design sentence "the files that tell an agent how to work" is made true,
  or narrowed to the list.
