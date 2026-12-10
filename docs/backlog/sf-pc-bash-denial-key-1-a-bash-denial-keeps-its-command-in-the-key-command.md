# SF-PC-BASH-DENIAL-KEY-1: the PC report reads the command of a Bash denial from the key that no run has measured

**OPEN.** Filed 2026-12-10 by SF-PC-BUILDER-GH-DENIED-1. Kind: probe.

> **Open board** | Open work | 120 | **SF-PC-BASH-DENIAL-KEY-1** | **The PC report reads a Bash denial's command from a key that no run has measured** |

## What is wrong

The PC report names each command that Claude Code denied a builder. It
reads the command from the key `command` of `tool_input`. The fourth sandbox
run measured that key for a `PowerShell` denial. No run or source shows the
key of a `Bash` denial. If the key is different, the report names the tool
with no command.

## What it must prove

- A probe on the PC: a `claude -p` call that allows no `Bash` command asks
  for one, with `--output-format json`. The probe records the keys of
  `tool_input` in the denial.
- If the key is not `command`, a test with that shape and a change to the
  reader, with a mutation check.
