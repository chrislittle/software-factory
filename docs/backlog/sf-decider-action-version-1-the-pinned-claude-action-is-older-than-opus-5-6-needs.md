# SF-DECIDER-ACTION-VERSION-1: the pinned Claude action installs a Claude Code older than Anthropic names for Opus 5.6

**OPEN.** Filed 2026-12-31 by SF-MODELS-5-6-1. Kind: template and probe.

> **Open board** | Open work | 150 | **SF-DECIDER-ACTION-VERSION-1** | **The decider asks for Claude Opus 5.6 with Claude Code 2.1.345, and Anthropic names 2.1.354 or later for it** |

## What is wrong

The decider workflow (`factory-decider.yml`) pins
`anthropics/claude-code-action` at v1.0.298. The code of the action at that
commit installs Claude Code 2.1.345 (`src/entrypoints/run.ts`, read
2026-12-31). Since SF-MODELS-5-6-1 the workflow gives it
`--model claude-opus-5-6`.

Anthropic's page says: "Use Claude Code v2.1.354 or later with Opus 5.6 and
Sonnet 5.6" (https://code.claude.com/docs/en/model-config.md, read
2026-12-31). That page does not say what an older version does with the name.
The page of errors (https://code.claude.com/docs/en/errors.md, read
2026-12-31) has two entries for it. Claude Code sends a model id that it does
not know as it is. The Claude API can refuse a Claude Code that is too old,
with error 400.

**Measured 2026-12-31 on a PC:** Claude Code 2.1.346, also older than 2.1.354,
got `--model claude-opus-5-6` and the same limits as the workflow. It read one
file, wrote the answer, and ended with success. Its record names
`claude-opus-5-6` as the model used. It first printed
`[claude-code:unrecognized_model]`. So the older version works with the name.

A run with 2.1.345 in the workflow itself is not measured. If that step fails,
the answer is not sure, and each new job waits for the owner.

On 2026-12-31, v1.0.298 was the newest release of the action. Only its branch
`main` had a newer Claude Code (2.1.358). The factory pins a release, not a
commit of a branch between two releases.

Read again on 2026-12-31 at 15:15 UTC (SF-MODEL-NEWEST-1): v1.0.298 of 2026-12-12
is still the newest release, and `main` still installs 2.1.358.

## What to do

- When a release of the action installs 2.1.354 or later, read its changes
  and pin its commit in the workflow, the test and the design (section 5, The
  two jobs of the decider workflow).
- In the same change, give the decider `--model opus` in place of the exact id,
  and write "Newest Claude Opus" in the entry `decider-workflow` of the
  catalogue. Not before: with 2.1.345, `opus` gives Opus 5.5
  (https://code.claude.com/docs/en/model-config.md, Version history, read
  2026-12-31), and a step back to 5.5 is not allowed. After it, the decider
  moves to a newer model when the pin of the action moves, not on the day of a
  release. The design says so.
- If the decider must run before that release, run it one time in the sandbox
  with 2.1.345. If the step fails, `--model claude-opus-5-5` is the way back:
  that model is still active.

## What it must prove

- The pinned commit is a release that installs Claude Code 2.1.354 or later,
  or a sandbox run shows that the model step passes with 2.1.345.
- The log of that sandbox run names Claude Opus 5.6 as the model.
- The test of the pin in `tests/unit/DeciderWorkflow.Tests.ps1` holds the new
  commit.
