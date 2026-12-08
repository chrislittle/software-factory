# SF-PC-WORKER-CLEAN-ENV-1: a PC worker inherits the environment of the Claude Code session that started the PC command

**DONE 2026-12-08.** PR: fix/sf-pc-worker-clean-env-1-clean-environment. Filed 2026-12-08 by SF-PC-BUILDER-GH-DENIED-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-WORKER-CLEAN-ENV-1** | 2026-12-08. **A PC builder and the sign-in read now start without the variables of the Claude Code session that ran the PC command** |

## What is wrong

Seen on 2026-12-08 during the probes of SF-PC-BUILDER-GH-DENIED-1. The PC
command runs inside a Claude Code Desktop session (the scheduled task).
`Start-SfPcWorkerProcess` starts the worker with the environment of that
process. So the worker's `claude` gets the parent session's variables, for
example `CLAUDECODE=1`, `CLAUDE_CODE_CHILD_SESSION=1`,
`CLAUDE_CODE_SESSION_ID`, `CLAUDE_CODE_HOST_SESSION_ID`,
`CLAUDE_CODE_SESSION_ATTENDED` and the parent's messaging pipe name and token
(`CLAUDE_CODE_MESSAGING_SOCKET`, `CLAUDE_CODE_MESSAGING_TOKEN`).

A builder is a separate worker. It must not act as a part of the session
that started it, and it must not hold that session's connection details. No
harm was measured: probes D and F, with these variables removed, worked the
same as probes C and E. What the parent's variables make Claude Code do in a
child is not verified from the documentation.

## What to build

- `Start-SfPcWorkerProcess` starts the worker with these variables removed:
  each name that starts with `CLAUDECODE`, `CLAUDE_CODE_` or
  `CLAUDE_AGENT_SDK_`, and `CLAUDE_PID`. It keeps the rest of the
  environment, because `claude`, `gh` and `git` need PATH and the user's
  profile folders.
- The status and stop scripts need no change.

## What it must prove

- A test with a real child process: the worker's environment has none of
  these names, and keeps PATH.
- A mutation check for the rule.
- The next sandbox run of a PC builder works with the clean environment
  (SF-PC-WORKER-SANDBOX-1).
