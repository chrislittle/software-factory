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

## Done (2026-12-08)

**What changed.**

- A new rule, `Test-SfPcSessionVariableName`
  (`src/SoftwareFactory/Private/workers/PcSessionVariable.ps1`, pure logic).
  It removes each name that starts with `CLAUDECODE`, `CLAUDE_CODE_` or
  `CLAUDE_AGENT_SDK_`, and `CLAUDE_PID`, and ignores case. It keeps 20
  sign-in names of the `CLAUDE_CODE_` family (OAuth token, provider choice,
  client certificates) and every `ANTHROPIC_*` name. The tool needs those to
  sign in (https://code.claude.com/docs/en/env-vars.md, read 2026-12-08).
  The design gives the reasons (section 7, How the PC command works).
- `Start-SfPcWorkerProcess` starts the wrapper through
  `Invoke-SfPcWithoutSessionVariable`. With UseShellExecute set to true,
  .NET refuses a changed environment for the start (measured). So the start
  removes the variables from its own process for the start only, and puts
  each one back in a `finally`. The wrapper changes no variable, so the tool
  gets the same environment. The worker still starts with a hidden window
  and outlives the PC command: the tests of PcWorkerScript.Tests.ps1 pass
  unchanged.
- The sign-in read (`Invoke-SfPcToolCommand`) uses the same rule on the
  copy of the environment of its own start (UseShellExecute false). It
  answers whether the builder can sign in, so it reads with the builder's
  environment. One example: `CLAUDE_CODE_SIMPLE=1` makes Claude Code read
  no OAuth token and no keychain credential.
- Found on the way, and measured: PowerShell gives a .NET string parameter
  an empty string for `$null`. So `SetEnvironmentVariable($name, $null)`
  left the variable on Windows with an empty value. The removal uses
  `[NullString]::Value`. The trap is now in the powershell-traps skill.

**Tests.** `tests/unit/PcSessionVariable.Tests.ps1`, 33 tests. They cover
the rule, names to remove and names to keep (lower case too, and each of
the 20 sign-in names). Real local pwsh processes write the names of their
environment, never the values: the worker's tool and the sign-in read have
no session name, and keep PATH, the sign-in names and `ANTHROPIC_BASE_URL`.
The PC command keeps its own variables and values after the start, also
when the start throws. The new tests failed before the code for the right
reason: the child process listed the session names.

**Mutation checks: 14 applied, 14 caught.** M1-M3 each prefix removed;
M4 `CLAUDE_PID` removed; M5 `CLAUDE_PID` as a prefix; M6 sign-in names not
kept; M7 compare with case; M8 the selection gives every name; M9 the
selection gives one list object; M10 the worker starts without the removal;
M11 nothing put back; M12 put back only on success; M13 removal with
`$null`; M14 the sign-in read keeps the session variables.

**Left to measure.** The item's sandbox line stays open: the next sandbox
run of a PC builder with the clean environment (SF-PC-WORKER-SANDBOX-1).
SF-PC-WORKER-CLEAN-ENV-2 tracks it, with the other variables of the
Desktop session that the rule keeps, and the owner's own `CLAUDE_CODE_`
settings that the rule removes.

**Review round 1 (2026-12-08), on 97c250c: NOT SHIP, 1 must-fix.**

1. Must-fix: Claude Code sets two more session variables whose names are
   outside the prefixes. `CLAUDE_EFFORT` is the effort level of the session.
   `CLAUDE_JOB_DIR` is the job folder of a background session, where Write
   and Edit do not ask for permission (env-vars page, read 2026-12-08).
   Fixed: the rule removes both, by exact name, with tests in any case and
   in the real child processes. The env-vars page lists no other name
   outside the prefixes that Claude Code sets in its processes (checked
   2026-12-08). SF-PC-WORKER-CLEAN-ENV-2 now says what is left: two names
   that the page does not list (`AI_AGENT`, `CLAUDE_PREVIEW_CLASSIFIER_FLOOR`).
   The two `MCP_*` names are settings on the page, so the rule keeps them on
   purpose.
2. `CLAUDE_CODE_GIT_BASH_PATH` is the owner's path of Git Bash on Windows,
   and the rule removed it. Fixed: the rule keeps it, so it keeps 21 names
   (the list is now `$script:SfPcKeptVariableNames`). A test checks it in
   any case and in the real child processes.
3. Note: the names can be removed inside `run-worker.ps1` instead, so that
   no process environment changes. Considered, and not done. The brief
   asks for a clean environment in the wrapper too. Removal in the wrapper
   leaves the session's messaging token in the wrapper process for the life
   of the worker. It also needs the rule a second time in the wrapper text,
   or a list of names in `worker-command.json`. The review confirmed the
   current way is safe: the start runs in a short-lived child pwsh, nothing
   runs beside it, and the `finally` also runs on a pipeline stop.

Mutation checks of round 1: 4 applied, 4 caught (R1 `CLAUDE_EFFORT` not
removed, R2 `CLAUDE_JOB_DIR` not removed, R3 `CLAUDE_CODE_GIT_BASH_PATH` not
kept, R4 the exact names as prefixes). The 14 of the first build were run
again on the new code: 14 caught. R4 is M5 on the new code, so the run had
17 distinct mutations, and each one was caught.