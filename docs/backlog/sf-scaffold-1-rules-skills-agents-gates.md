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
  Boundary; and tests of the helpers: ExternalGuard, CodeOnly, and the node
  harness test.
- `.github/workflows/ci.yml` on GitHub-hosted Ubuntu runners, with the final
  job `CI result`.
- One OPEN item for each build area of design section 10, stages 1 and 2, and
  the Azure Functions fallback as a PARKED item.

**Mutation checks.** Each gate was broken on purpose and run: the list, with
each result, is in the pull request.

**Left out of the target's rules, on purpose:** the product facts (Azure
virtual machines, disks, sizes, migrations, the dashboard, the web service,
the lab and its budget, the public release export), bundle mode, the release
note lines, the lab-test list, the manual check, the plain-language gate tool,
the UX strings gate, the inert-test detector and the parallel Pester shards.
The pull request says why for each.
