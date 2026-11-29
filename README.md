# software-factory

The Software Factory works the backlog of a repository with AI workers: builders,
reviewers, CI and merging by rules, watched and steered from one app.

- Design (authoritative): [docs/design.md](docs/design.md)
- Rules for every agent: [CLAUDE.md](CLAUDE.md) (the standing brief and the hard rules)
  and [AGENTS.md](AGENTS.md) (how work is claimed, branched, tested, reviewed and merged),
  with the topic skills in [.claude/skills](.claude/skills)
- Work items: [docs/backlog](docs/backlog) - see the board with `./tools/Update-SfBoard.ps1`
- Checks: `./tools/Invoke-SfTests.ps1`
- Status: designed 2026-11-28; being proven against `factory-sandbox` before any real repository.
