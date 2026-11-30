# SF-RISKY-FLOOR-2: some files that steer an agent are not on the floor of risky paths

**DONE 2026-11-30.** PR: feat/sf-risky-floor-2. Filed 2026-11-30 by SF-RISKY-FLOOR-1 (review). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RISKY-FLOOR-2** | 2026-11-30. **A change to the rule or settings files of Claude Code, Copilot, Gemini CLI, Cursor, OpenAI Codex or Devin always needs the security pass** |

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

SF-REVIEWER-RULES-CHECKOUT-1 closes the import case once reviewers read
their rules from main.

## What it must prove

- A design decision: which more names go on the floor (at least
  `CLAUDE.local.md`, `**/CLAUDE.local.md`, `GEMINI.md`, `.cursor/**`,
  `.mcp.json`), and whether imported files are covered by
  SF-REVIEWER-RULES-CHECKOUT-1 instead.
- A guard test for each new name with no security pass, and a mutation for
  each.
- The design sentence "the files that tell an agent how to work" is made true,
  or narrowed to the list.

## Done (2026-11-30)

**What changed.** The floor of risky paths (`Get-SfRiskyPathFloor`) has 19
more patterns, each named by a tool's own documentation, read 2026-11-30:

- Claude Code: `CLAUDE.local.md`, `**/CLAUDE.local.md`, `.mcp.json`
  (Claude Code memory and MCP pages). `.claude/CLAUDE.md`, `.claude/rules` and
  `.claude/settings.json` were already under `.claude/**`.
- GitHub Copilot: `GEMINI.md` and `CLAUDE.md` are read by Copilot too;
  `REVIEW.md`, `**/REVIEW.md` (Copilot code review); `.agents/**` (Copilot CLI
  skills). `.github/instructions` and `.github/agents` were already under
  `.github/**`.
- Gemini CLI: `GEMINI.md`, `**/GEMINI.md`.
- Cursor: `.cursor/**` (rules in `.cursor/rules`, MCP servers in
  `.cursor/mcp.json`).
- OpenAI Codex: `AGENTS.override.md`, `**/AGENTS.override.md`, `.codex/**`.
- Devin (formerly Windsurf): `AGENTS.local.md`, `**/AGENTS.local.md`,
  `AGENT.md`, `**/AGENT.md`, `.windsurfrules`, `.windsurf/**`, `.devin/**`.

docs/design.md, section 5, Merging, now says the floor is exactly its list,
names each source and the date, and says that a file a rule file imports is
not on the floor: that gap is open, and SF-REVIEWER-RULES-CHECKOUT-1 will
close it (review round 1 and the sibling review). The sentence "the
files that tell an agent how to work" is narrowed to "the rule and settings
files that the documentation of an agent tool names". Section 7 says that
every floor pattern that starts with `**/` counts for routing by rules 1 and 2
only. The help of `Get-SfRiskyPathFloor` and `Test-SfRouteEntryRisky` says
the same.

**Tests.** Guard.Tests.ps1: a guard case for each new pattern, with no
security pass and both settings lists empty (26 cases; each new pattern has
one case that only it matches). Settings.Tests.ps1: the exact list; a new test
that reads the design's list and holds the code to it (the design and the
code are one list); risky and not-risky cases for the new names. Route.Tests.ps1:
10 Paths entries on the new floor go to the PC builder.

**Mutation checks: 20 applied, 20 caught.** Each of the 19 new patterns was
removed from the floor alone, and the Guard.Tests.ps1 case for that pattern
failed. The first run had 2 survivors: `.windsurf/**` and `.devin/**`. Their
test paths (`.windsurf/rules/review.md`, `.devin/rules/review.md`) also
matched `**/REVIEW.md`, because case is ignored. The test paths are now
`rules/style.md`, and both mutations are caught. One more mutation took
`.devin/**` out of the design's list: the design-list test failed.

**Found on the way.**

- `**/REVIEW.md` makes every file named `review.md`, in any case and any
  folder, risky. That costs one more security pass, never a missed one, and
  the design accepts a false "risky" (section 5).
- The agent templates (`src/SoftwareFactory/Templates/bootstrap/agents/`) do
  not list the floor: the security reviewer template says "a path of the
  factory's floor of risky paths", and the reviewer template lists only the
  rules it reads. They need no change.

**New item.** SF-RISKY-FLOOR-3: paths that can steer an agent but that no page
read so far names (`.gemini/**`, `.cursorrules`, `.vscode/mcp.json`, a nested
`.claude` or `.mcp.json`, and rule file names that a tool's settings choose).

### Review round 1 (2026-11-30)

- MUST FIX: the design said the floor is exactly the files the pages name,
  but the Claude Code memory page (read 2026-11-30) says that the rules in a
  subfolder's `.claude/rules` load on demand. `src/.claude/rules/x.md` was not
  risky. Fixed: `**/.claude/**` is on the floor, with its own design bullet.
  The Cursor rules page names `.cursor/rules` only, and nested folders for
  `AGENTS.md` only, so a `.cursor` folder in a subfolder stays off the floor.
  SF-RISKY-FLOOR-3 now says that, with the page's reason, and no longer
  lists a nested `.claude`.
- NOTE: the design and the help of `Get-SfRiskyPathFloor` said that
  SF-REVIEWER-RULES-FROM-MAIN-1 "is the control" for imported files. That
  item is still open. Fixed: both now say the gap is open, and that
  SF-REVIEWER-RULES-CHECKOUT-1 will close it. The sentence after the list
  ("The reviewers read the repository's rules from the default branch") said
  the same as a fact; it now says "will read", with the item marked open.
- NOTE: a line in design section 7 was too long. Fixed: rewrapped.
- Tests: Guard.Tests.ps1 has 2 more cases (`src/.claude/rules/x.md`,
  `pkg/a/.claude/settings.json`); Settings.Tests.ps1 and Route.Tests.ps1 have
  the new path; the design-list test counts 17 bullets.
- Mutation checks: 2 applied, 2 caught. Removing `**/.claude/**` from the
  floor failed 2 guard cases, 5 settings tests and 1 route test. Removing its
  bullet from the design failed the design-list test.
- From the review of feat/sf-reviewer-rules-from-main-1: that branch closes
  SF-REVIEWER-RULES-FROM-MAIN-1 for the start record and the templates only.
  The checkout and the import case move to SF-REVIEWER-RULES-CHECKOUT-1.
  Fixed: docs/design.md, the help of `Get-SfRiskyPathFloor`, this file and
  SF-RISKY-FLOOR-3 now name SF-REVIEWER-RULES-CHECKOUT-1 for the import case.
  Its item file arrives with that branch.
