# Owner actions

What only the owner can do. The build session adds a line here instead of
stopping to ask, and moves to other work. Each line says what to do, where,
and what waits for it.

## Open

1. **Decide who makes the merge call** (SF-ROUTINE-PROBES-1, probe 3).
   - What was measured: GitHub merges a pull request at a named commit, and
     refuses when the head moved. A Claude Code routine could not make that
     call: its auto mode safety check refused it before it reached GitHub.
   - The build session does not change a Claude safety setting.
   - Choice A (recommended): in the coordinator routine's settings on
     claude.ai, allow the one call `gh api -X PUT repos/<owner>/<repo>/pulls/<n>/merge`
     for the sandbox repositories. The guard still decides every merge first.
   - Choice B: the Azure Functions coordinator makes the merge with the
     factory's GitHub App (about $2.50 to $10 a month, design section 5).
   - What waits: the factory's own merges in the sandbox. Everything else goes
     on.

## Done

- 2026-11-29: `factory-sandbox-new` made (private, empty), with the owner's
  approval in the conversation, for the bootstrap's new-project test.
- 2026-11-28: the Claude GitHub App is installed on `factory-sandbox` and
  `factory-sandbox-public`.
- 2026-11-28: the GitHub App for the sandbox is made, with no private key.