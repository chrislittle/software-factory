# SF-MODEL-CLAIM-PROBE-1: no cloud run shows that the claim comment names the model

**OPEN.** Filed 2026-12-31 by SF-MODEL-NEWEST-1. Kind: measurement in the sandbox.

> **Open board** | Open work | 152 | **SF-MODEL-CLAIM-PROBE-1** | **No cloud run shows that the log of the session is there when the claim is made, so each job can say "Model: Not known"** |

## What is wrong

The claim comment of a cloud worker names the model that its session uses
(SF-MODEL-NEWEST-1). The factory's code reads it from the log of the session.
Nobody has measured in a cloud session that the log is there at the moment
of the claim. If it is not there, each claim says `Model: Not known`. The worker
starts as before, but the owner does not see which model did the work.

What is known on 2026-12-31:

- Claude Code gives the id of the session to each command in
  `CLAUDE_CODE_SESSION_ID`
  (https://code.claude.com/docs/en/env-vars.md, read 2026-12-31).
- The log is `~/.claude/projects/<project>/<session-id>.jsonl`. The page says
  that the form of its lines "is internal to Claude Code and changes between
  versions" (https://code.claude.com/docs/en/sessions.md, read 2026-12-31).
- Measured on a PC with Claude Code 2.1.358: when a command ran, the log already
  held the message that called it. That session had `CLAUDE_CODE_EAGER_FLUSH`
  set to 1. No page names that variable, and its value in a cloud session is not
  known.
- The prompt of a cloud worker downloads PowerShell before it runs the start
  command. So the model gave earlier answers in that session.

## What to do

Run one job in a sandbox repository with a cloud worker, and read its claim
comment. A smaller probe: in a cloud scheduled task with the model `opus`, run
one command that prints if the file for `CLAUDE_CODE_SESSION_ID` is there, and
the last model that it names. The command must not print the log or another
variable.

Before the run, change the sandbox as `docs/owner-actions.md`, action 22, says:
the tasks and the registry of the sandbox. If not, the control panel still names
the old model as the model asked for.

If the log is not there, find another source for the model, or write the line
later in the session. SF-MODEL-SWITCH-RECORD-1 has the record at the end.

## What it must prove

- In a sandbox run, the claim comment has the line `Model: <id>`.
- That id is the model that the log of the same session names at its end.
- The control panel shows that id as the model used, and "Newest Claude Opus"
  as the model asked for.
