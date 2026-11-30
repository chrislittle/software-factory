# SF-RISKY-FLOOR-3: some paths can steer an agent, but no documentation page read so far names them, so they are not on the floor

**OPEN.** Filed 2026-11-30 by SF-RISKY-FLOOR-2. Kind: code.

> **Open board** | Open work | 98 | **SF-RISKY-FLOOR-3** | **A change to some files that can steer an agent needs no security pass, because no page read so far names them: .gemini, .cursorrules, .vscode/mcp.json, and a .cursor folder or .mcp.json file in a subfolder** |

## What is wrong

SF-RISKY-FLOOR-2 put on the floor of risky paths only the files that a
documentation page names, read 2026-11-30 (docs/design.md, section 5,
Merging). These paths were not in the pages read, and they are not on the
floor:

- `.gemini/**` (the Gemini CLI settings and custom commands). The Gemini CLI
  settings page was not read: its address gave HTTP 404.
- `.cursorrules` (the old Cursor rule file). The Cursor rules page does not
  name it.
- `.vscode/mcp.json` (the MCP servers of VS Code). GitHub's page names it only
  as a place where VS Code users keep settings.
- A `.mcp.json` file in a subfolder. The Claude Code MCP page names
  `.mcp.json` "at your project root" only. A `.claude` folder in a subfolder
  is on the floor (`**/.claude/**`): the Claude Code memory page says that
  the rules in a subfolder's `.claude/rules` load on demand.
- A `.cursor` folder in a subfolder (for example `pkg/.cursor/rules`). The
  Cursor rules page says the project rules "live in `.cursor/rules`", and
  names nested folders for `AGENTS.md` only, not for `.cursor`.
- A rule file name that a tool's own settings choose: Gemini CLI
  `context.fileName`, and OpenAI Codex `project_doc_fallback_filenames`. The
  floor holds fixed names, so it cannot hold a name that a settings file
  chooses. The Codex settings (`.codex/**`) are on the floor; the Gemini CLI
  settings are not.
- The rule files of other agent tools that the factory does not name yet, for
  example Cline and Aider.

A branch that changes one of these can change what an agent obeys, and no
security pass is needed. This is traced, not run.

## What it must prove

- For each path above: the documentation page, with the date read, that says
  the tool reads it, and the path added to the floor with a guard test and a
  mutation; or a sentence in docs/design.md that says why it stays off.
- A decision on the names that a tool's settings choose: either the floor
  holds the settings file of each such tool, or the design says that
  SF-REVIEWER-RULES-FROM-MAIN-1 will close the gap for them.
