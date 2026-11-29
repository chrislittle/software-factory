# SF-SCAFFOLD-1: the repository gets the rules, skills, agents, test runner, gates and CI it is built under

**DONE 2026-11-28.** PR: chore/scaffold-rules.

> **Open board** | Closed since this list was last checked | 1 | **SF-SCAFFOLD-1** | 2026-11-28. **The repository has its agent rules, skills, saved agents, test runner, gates, CI and first work items.** |

## What it is

Before any part of the factory is built, the repository needs the rules every
agent works under, adapted from the target repository's rules: the standing
brief, how work is done, the topic skills, the saved builder and reviewer
agents, the test runner, the gates, CI, and one work item for each build area
of `docs/design.md` section 10, stages 1 and 2.

## Done (2026-11-28)

**Built.**

- `CLAUDE.md` (imports `AGENTS.md`): what the repository is, `docs/design.md`
  as the authority, the "Every task" block and 15 hard rules, each with its
  `copilot-rule` summary.
- `AGENTS.md`: the order of authority, where a new agent rule goes, branches,
  commits and pull requests, who merges, CI watching, tests, mutation checks,
  the independent review, the security pass on risky paths, the gates, and
  what never to do.
- Nine skills in `.claude/skills/`: review-rules, review-traps,
  security-review, writing-tests, powershell-traps, az-cli-traps, owner-words,
  backlog-items, schemas-and-contracts.
- Three saved agents in `.claude/agents/`: sf-builder, sf-reviewer,
  sf-security-reviewer.
- `tools/Invoke-SfTests.ps1` (Pester install check, Pester 5.9.1 pinned, the
  analyzer, the suite, the node tests), `tools/Invoke-SfJsTests.ps1`,
  `tools/Update-SfBoard.ps1`, `tools/Update-SfCopilotInstructions.ps1` and the
  files it writes (`.github/copilot-instructions.md`,
  `.github/skills/code-review/SKILL.md`).
- Test helpers: `tests/unit/_ExternalGuard.ps1`, `tests/unit/_CodeOnly.ps1`,
  `tests/js/_harness.js`.
- Gates: SourceHygiene, NoLiveIdentifiers, CopilotInstructions, Ledger,
  Boundary, CiResult; and tests of the helpers: ExternalGuard, CodeOnly, and the node
  harness test.
- `.github/workflows/ci.yml` on GitHub-hosted Ubuntu runners, with the final
  job `CI result`.
- One OPEN item for each build area of design section 10, stages 1 and 2, and
  the Azure Functions fallback as a PARKED item.

**Tests.** Pester 91 passed at the first commit; the review fixes added 23
test cases (Boundary 6, ExternalGuard 3, NoLiveIdentifiers 14). Node harness 10/10.

**Mutation checks: 31 applied, 31 caught.**

| # | Mutation | Caught |
|---|---|---|
| 1-2 | SourceHygiene: a BEL character; a backtick-a escape | yes |
| 3-6 | NoLiveIdentifiers: an email at a real-looking domain; a GitHub URL naming a real-looking account; an id that is not a placeholder; a Key Vault host | yes |
| 7-8 | CopilotInstructions: a skill description changed without the tool; a hard rule with no copilot-rule summary | yes |
| 9-12 | Ledger: an OPEN item with no board line; an unknown section; a DONE item in an open section; an OPEN item with no "What it must prove" | yes |
| 13-16 | Boundary: `gh pr merge` in a step file; `fetch` in an app file; `Invoke-RestMethod` in a cmdlet; the scanner forgets `gh` | yes |
| 17-18 | CiResult: passes a skipped or cancelled job; no longer needs the node tests | yes |
| 19 | ExternalGuard: `gh` no longer blocked | yes |
| 20 | Node harness: a file with no test no longer fails | yes |
| 21-23 | ExternalGuard: `-C`, `-c`, `--git-dir` no longer skip their value | yes |
| 24-26 | Boundary: no git value options; Start-Process not read; Invoke-Expression not read | yes |
| 27-29 | NoLiveIdentifiers: the old one-form GitHub pattern; no ghcr.io; no onmicrosoft.com or queue host | yes |
| 30 | NoLiveIdentifiers: `\b` instead of the lookbehind before github.com | yes |
| 31 | NoLiveIdentifiers: the `www.` form no longer read | yes |

**Independent review (sf-reviewer): FIX FIRST, 3 findings, all fixed.**

1. Both git gates took the value of `-C` or `-c` as the verb, so
   `git -C dir push` reached a real remote in a test and passed the Boundary
   gate. Fixed: both skip the value of each option that takes one. The
   Boundary gate also finds `Start-Process` and `Invoke-Expression` of a
   blocked command.
2. NoLiveIdentifiers read only `github.com/<owner>/`. Fixed: it reads a profile
   URL with no slash, the SSH remote, raw and api URLs, ghcr.io, github.io, the
   tenant's onmicrosoft.com domain and more Azure host kinds.
3. This Done section pointed to the pull request for the mutation list and the
   reasons below. Fixed: they are here.

**Re-review of the fixes (sf-reviewer): FIX FIRST, 1 must fix, 1 should fix, both fixed.**

1. The test count in this section was wrong. Fixed.
2. The widened GitHub pattern read `docs.github.com/en` as the account `en`,
   because a dot is a word boundary. Fixed with a lookbehind, a test of four
   subdomains that must not match, and one expected account for each form.

Its notes and two older gaps went into SF-GATES-2. A last check of that commit
found the lookbehind dropped `www.github.com/<account>`; fixed with a test.

**Found on the way.**

- `Remove-Item` on `function:global:<name>` removes nothing and reports
  nothing (measured). The guard's unblock uses the plain `function:<name>`
  path, and a test proves the functions are gone.
- A mutation check of the guard runs real git. The first version of the new
  guard test called git in the working copy, and its mutation check pushed this
  branch to GitHub (the commit was this branch's own). The test now uses a new
  local repository whose origin is a folder that does not exist.
- The pinned `actions/checkout` SHA is the v7.0.1 tag's commit (read with the
  GitHub REST interface, 2026-11-28).

**Left out of the target's rules, on purpose.**

| Left out | Why |
|---|---|
| Every product fact (virtual machines, disks, sizes, guest scripts, networking, quota, the dashboard, the web service, lab drills) and their skills | They do not apply to the factory. |
| Bundle mode | One item per pull request until the factory proves otherwise. |
| Release note lines, the lab-test list, the release skill, the public-copy export check | This repository has no operators and no public release. |
| The manual check in review, screenshots | There is no manual. |
| The plain-language gate tool, the UX strings gate | No screen yet; SF-APP-1 adds a gate when the app has text. |
| The inert-test detector, parallel Pester shards | Small suite; added when needed. |
| Agent memory folders | Design rule 4: state lives in the repository. A new trap kind goes into the review-traps skill. |
| The release security scan (layer 3) | No releases here. The security pass and the owner's branch scan stay. |

**Left for a new item:** SF-GATES-2 (the review's notes: unsourced Copilot
facts in the instructions tool, file kinds the Boundary and SourceHygiene
gates do not read).
