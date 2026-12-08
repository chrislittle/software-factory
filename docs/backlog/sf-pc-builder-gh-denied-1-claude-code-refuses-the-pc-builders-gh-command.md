# SF-PC-BUILDER-GH-DENIED-1: Claude Code refuses the PC builder's gh command, so the builder cannot read its start record

**OPEN.** Filed 2026-12-08 by SF-PC-WORKER-SANDBOX-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 101 | **SF-PC-BUILDER-GH-DENIED-1** | **The Claude Code builder on the PC cannot run gh, so it cannot read its start record, push or post its end record** |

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

## What to build

1. A probe on the PC, with no job: run the factory's exact call in a fresh
   folder with a one-line brief that runs one `gh api` read of a public
   sandbox comment. Record whether it runs, and the Claude Code version.
   Then try the documented forms one at a time: `--allowedTools "Bash(gh *)"`
   and `--allowedTools "Bash(git *),Bash(gh *)"`, and a
   `permissions.allow` rule in the clone's `.claude/settings.json`. Record
   the mode the session reports.
2. Change `Get-SfPcWorkerCommand` (and its design section 7 text) to the
   form the probe proves. Allow only what the builder needs: `git`, `gh`,
   `pwsh` and the target's test command. Cite the page and the date.
3. Check the Copilot CLI call the same way (SF-COPILOT-CLI-1 measured a call
   that denied `git push` and `gh`).

## What it must prove

- A test: the builder's call holds the allow entries that the probe proved,
  and no wider entry.
- A mutation check for each entry.
- In `factory-sandbox`: a Claude Code builder on the PC reads its start
  record, pushes its branch and posts its end record
  (SF-PC-WORKER-SANDBOX-1).
