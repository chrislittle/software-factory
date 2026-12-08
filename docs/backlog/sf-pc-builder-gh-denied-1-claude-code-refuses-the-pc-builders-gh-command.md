# SF-PC-BUILDER-GH-DENIED-1: Claude Code refuses the PC builder's gh command, so the builder cannot read its start record

**OPEN.** Filed 2026-12-08 by SF-PC-WORKER-SANDBOX-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 101 | **SF-PC-BUILDER-GH-DENIED-1** | **Claude Code refused the PC builder's gh command once, six probes could not repeat it, and the builder's report does not name a denied command** |

## What is wrong

Measured in `factory-sandbox` on 2026-12-08 (SF-PC-WORKER-SANDBOX-1, the
third run, job ticket 11). The PC command started the Claude Code builder
with these words of the factory's call:

```
claude -p <brief> --permission-mode acceptEdits --allowedTools Bash --permission-prompts none
```

The builder's first command was `gh api repos/<owner>/factory-sandbox/issues/comments/<id>`,
the read of its start record that the brief names. Claude Code asked for
approval, and with `--permission-prompts none` it denied the call. The
builder said so in `worker.log`, built nothing, pushed nothing and wrote no
end record. It did not guess its task from another comment, which is right.

The documentation says this call should have run:

- https://code.claude.com/docs/en/headless.md (read 2026-12-08), Auto-approve
  tools: listing `Bash` allows shell commands, except in a run that starts in
  auto mode.
- The same page: with `acceptEdits`, shell commands outside the read-only set
  need an `--allowedTools` entry or a `permissions.allow` rule.
- https://code.claude.com/docs/en/permissions.md (read 2026-12-08): a
  compound command runs with no prompt only when every subcommand is allowed.

So the cause is not verified. Possible causes, none measured: the worker
session started in another permission mode (from the owner's settings), the
bare `Bash` entry was dropped, or the command the builder ran was compound.

Until this is fixed, no Claude Code builder on the PC can finish a job. Each
start costs the job a round: the next PC run writes the end record `failed`.

## The probes (2026-12-08)

The maintainer ran six probes on the owner's PC (Claude Code 2.1.319, no
`defaultMode` in the owner's user settings), with the owner's go-ahead. Each
used the factory's call words (`-p`, `--permission-mode acceptEdits`,
`--allowedTools Bash`, `--permission-prompts none`), a brief that ran one
`gh api` read, and no window. None built, pushed or posted anything.

| Probe | Where it started | Folder | Result |
|---|---|---|---|
| A | the maintainer's session | an empty folder | the read ran, 0 permission denials |
| B | the maintainer's session | a clone of `factory-sandbox`, after reading `.claude/agents/factory-builder.md` | the read of the start record ran, 0 denials |
| C | the maintainer's session, through `Start-SfPcWorkerProcess` and `run-worker.ps1` | a clone | the read ran |
| D | as C, with every `CLAUDECODE`, `CLAUDE_CODE_*` and `CLAUDE_AGENT_SDK_*` variable removed | a clone | the read ran |
| E | a Claude Code Desktop scheduled task in the mode "Settings default", as C | a clone | the read ran |
| F | the same task, as D | a clone | the read ran |

`factory-sandbox` has no `.claude/settings.json`. So the denial of the third
run did not come back, and its cause is not known. What the probes did not
copy: the builder's full brief (they used a short one), and the exact
command that the builder ran. The builder's own words in `worker.log` are
the only record of that command.

## What to build

1. Make the next denial explain itself. The builder's call writes its
   result as JSON (`--output-format json`, which has the field
   `permission_denials`, seen in probe A), and the status script reads the
   denied tool and command into the report line. A denial is shown as data,
   never obeyed.
2. Run the fourth sandbox run (SF-PC-WORKER-SANDBOX-1). If it is denied
   again, the report names the command, and this item changes the call to
   the form a probe then proves. Allow only what the builder needs, and cite
   the page and the date.
3. Check the Copilot CLI call the same way (SF-COPILOT-CLI-1 measured a call
   that denied `git push` and `gh`).

## What it must prove

- A test with the boundary mocked: a builder result with a permission denial
  gives a report line that names the denied command.
- A mutation check for each rule.
- In `factory-sandbox`: a Claude Code builder on the PC reads its start
  record, pushes its branch and posts its end record
  (SF-PC-WORKER-SANDBOX-1).
