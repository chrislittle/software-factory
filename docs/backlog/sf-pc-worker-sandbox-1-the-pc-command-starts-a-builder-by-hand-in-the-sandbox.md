# SF-PC-WORKER-SANDBOX-1: the PC command, run by hand, takes one sandbox job from Ready to a pushed branch

**OPEN.** Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: sandbox run, on the PC. Waits for SF-WORKER-START-PC-1 on main.

> **Open board** | Stage 1: pieces | 102 | **SF-PC-WORKER-SANDBOX-1** | **The PC command and the PC builder scripts pass their tests, but no live run on the PC has started a builder yet** |

## What it is

SF-WORKER-START-PC-1 built the PC command and the start, status and stop
scripts of the Claude Code builder on the PC and of the GitHub Copilot CLI
builder on the PC. Every test mocks GitHub and the tools. No live run was
made in that branch: the scripts must first be on the default branch of
`factory-sandbox`, and the command reads them only from there.

The Copilot CLI call allows `git push` and `gh`, because a builder pushes.
SF-COPILOT-CLI-1 measured a call that denied both. The Claude Code call
uses `--permission-mode acceptEdits`, `--allowedTools Bash` and
`--permission-prompts none` (https://code.claude.com/docs/en/headless.md,
read 2026-12-05). Neither call is measured with the brief of the factory.

## What it must prove

- With the scripts on the default branch of `factory-sandbox` and a job at
  a start record of `claude-code-pc-builder`, one run of
  `Invoke-SfPcWorkerRun` by hand starts one worker, and the job gets a
  pushed branch and the builder's end record.
- A second run while the worker runs reads it as running, and starts no
  second worker.
- A run after the worker ended with no end record writes the end record
  `failed`.
- `factory:stopped` on the job ends the worker and every process that it
  started.
- The same for `copilot-cli-pc-builder`: its call pushes the branch, and it
  asks for no permission.
- No window shows on the owner's screen during the run, also for each
  process that Claude Code or Copilot CLI starts. SF-WORKER-START-PC-1
  measured only the wrapper, a pwsh tool, its child and their console host.
- What one run uses of the owner's plan.
- Never a real target repository.
