# SF-PC-WORKER-CLEAN-ENV-2: decide the other variables of the Claude Code session, and the owner's own settings, in a PC worker's environment

**OPEN.** Filed 2026-12-08 by SF-PC-WORKER-CLEAN-ENV-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 109 | **SF-PC-WORKER-CLEAN-ENV-2** | **A PC builder still gets two variables of the Claude Code session that the documentation does not list, and loses the owner's own CLAUDE_CODE_ settings outside the kept names** |

## What is wrong

SF-PC-WORKER-CLEAN-ENV-1 removes from a PC worker's environment each name
that starts with `CLAUDECODE`, `CLAUDE_CODE_` or `CLAUDE_AGENT_SDK_`, and
the names `CLAUDE_PID`, `CLAUDE_EFFORT` and `CLAUDE_JOB_DIR`. It keeps 21
names of the `CLAUDE_CODE_` family (20 sign-in names and
`CLAUDE_CODE_GIT_BASH_PATH`) and every `ANTHROPIC_*` name (design section 7,
How the PC command works).

Two edges of that rule are not decided:

1. The Claude Code Desktop session that the maintainer read on 2026-12-08
   also had four names outside the rule. Two of them are settings on the
   env-vars page (read 2026-12-08), so the rule keeps them on purpose:
   `MCP_CONNECTION_NONBLOCKING` and `MCP_SERVER_CONNECTION_BATCH_SIZE`.
   The page does not list the other two: `AI_AGENT` and
   `CLAUDE_PREVIEW_CLASSIFIER_FLOOR`. The rule keeps them, and what each
   one makes Claude Code or another tool do in a worker is not verified.
2. The owner can set a `CLAUDE_CODE_` name for his own `claude` that is not
   a kept name, for example `CLAUDE_CODE_USE_POWERSHELL_TOOL` or
   `CLAUDE_CODE_AWS_CHAIN_RESOLVE_TIMEOUT_MS`. The rule removes it, so a PC
   worker does not get it. The command cannot tell a setting of the owner
   from a variable of the session by its name.

The next sandbox run of a PC builder with the clean environment is also not
measured yet: the tests of SF-PC-WORKER-CLEAN-ENV-1 use real local
processes, never Claude Code.

## What to build

- Find the source of `AI_AGENT` and `CLAUDE_PREVIEW_CLASSIFIER_FLOOR`, and
  decide each one with its source. Add a name that the session sets to the
  rule, with a test.
- Decide point 2: either the settings file names the `CLAUDE_CODE_`
  settings that a PC worker keeps, or the design says that a PC worker does
  not get them. Ask the owner only if the choice changes what he does.

## What it must prove

- A test for each name added to the rule, and a mutation check.
- The next sandbox run of a Claude Code builder on the PC
  (SF-PC-WORKER-SANDBOX-1) signs in and works with the clean environment.
