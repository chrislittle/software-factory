# SF-WORKER-START-PC-1: a command on the PC reads the start records and runs the scripts of the PC work types

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code and sandbox run. Optional: SF-FLOWS-1 does not need it.

> **Open board** | Open work | 63 | **SF-WORKER-START-PC-1** | **An owner who sets a PC work type on gets no worker, because nothing on the PC reads the start record** |

## What it is

The owner decided on 2026-11-30 that the PC is not a default place
(SF-PC-WORKERS-DECISION-1): no PC work type is on by default
(SF-NO-PC-DEFAULT-1), and the end to end run of SF-FLOWS-1 does not need
one. This item is for an owner who sets a PC work type on. The part it
builds is the decided one: a command of the module in a PowerShell window,
with a time limit, as `Start-SfApp`.

Design section 7 (How a worker starts), the place `pc`. The contract is
built (`New-SfWorkerScriptInput`, `ConvertFrom-SfWorkerScriptResult`,
schemas `worker-script-input` and `worker-script-result`). This item builds:

- the command of the module that reads the start records of the PC work
  types from GitHub, through the boundary folder, and runs the scripts;
- the start, status and stop scripts of the Claude Code builder on the PC,
  as templates that SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 writes into a target;
- the same for the GitHub Copilot CLI builder on the PC (SF-COPILOT-CLI-1
  measured the call).

The Claude reviewer and the Claude security reviewer default to
`anthropic-cloud` after SF-NO-PC-DEFAULT-1. If an owner sets a PC reviewer
on, SF-REVIEWER-RULES-CHECKOUT-1 builds its script on this command. SF-MODEL-CHOICE-1 makes the
start scripts hand the model and the effort to the tool.

## What it must prove

- The command chooses a start record by its author
  (`Test-SfTrustedCommentAuthor`): a test with a fake start record from
  another account starts nothing.
- A kill-resume test: stop the command after the start, run it again, and
  one worker runs for the start record. A start record with its end record
  starts nothing.
- The start script runs from a clone of the default branch. A test: a job
  branch that changes the script does not change what runs.
- A start script answer of `refused` or `failed` gives the end record
  `failed`. A Not known answer writes nothing.
- A worker that ended with no end record gets the end record `failed`.
- The stop script runs for a job ticket with `factory:stopped`, and ends
  the worker's process.
- Whose account writes a PC reviewer's verdict and end record, so that they
  count from a trusted source of its kind (design section 5).
- The shared PC limit holds: with 4 PC builders running, no fifth starts.
- What a job of a PC work type does after a day with the PC off (design section 14.3).
- A mutation check for each rule, and no wait with no limit.
- One sandbox run: a job from Ready to a pushed branch on the PC.
