# SF-WORKER-START-PC-1: a command on the PC reads the start records and runs the scripts of the PC work types

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code and sandbox run. SF-FLOWS-1 needs it.

> **Open board** | Stage 1: pieces | 49 | **SF-WORKER-START-PC-1** | **A start record for a PC builder or a PC reviewer starts nothing, because nothing on the PC reads it** |

## What it is

Design section 7 (How a worker starts), the place `pc`. The PC is the
owner's computer, with Windows or macOS. The contract is built
(`New-SfWorkerScriptInput`, `ConvertFrom-SfWorkerScriptResult`, schemas
`worker-script-input` and `worker-script-result`).

The part to build is decided (SF-PC-WORKERS-DECISION-1, by the maintainer,
inside the owner's limits of 2026-11-30): one local scheduled task of
Claude Code Desktop, whose fixed prompt runs one command of the factory
module. The owner makes the task once, and presses nothing after that.
Nothing uses Windows Task Scheduler. The command is tested code, and the
model decides nothing about a job.

This item builds:

- the command of the module that reads the start records of the PC work
  types from GitHub, through the boundary folder, and runs the scripts. It
  makes one pass and ends, with a time limit;
- the fixed prompt of the Desktop task, and the line of the bootstrap's
  Your actions that gives it (design section 13);
- the start, status and stop scripts of the Claude Code builder on the PC,
  as templates that SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 writes into a target;
- the same for the GitHub Copilot CLI builder on the PC (SF-COPILOT-CLI-1
  measured the call);
- the call that starts the Copilot cloud agent, with `gh` as the owner
  (SF-COPILOT-AGENT-START-DECISION-1, choice A), with
  SF-WORKER-START-GITHUB-1.

SF-REVIEWER-RULES-CHECKOUT-1 builds the scripts of the Claude reviewer and
the Claude security reviewer on this command. SF-MODEL-CHOICE-1 makes the
start scripts hand the model and the effort to the tool.

The command and the scripts use nothing that only Windows or only macOS
has: no Windows Task Scheduler, no launchd, no registry key and no path of
one system. SF-WORKER-START-PC-MAC-1 runs the part once on macOS.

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
- What a job does after a day with the PC off (design section 14.3).
- A mutation check for each rule, and no wait with no limit.
- One sandbox run: a job from Ready to a pushed branch on the PC.
- The Desktop task runs the command: a local scheduled task of Claude Code
  Desktop with the fixed prompt runs the command, and the run's session
  shows what the command printed. The prompt holds no job details.
- A sandbox run where nothing is pressed after the task is made: a job goes
  from Ready to a pushed branch on the PC, and the owner presses nothing
  from the start record to the end record. Record each permission prompt
  of the first run, and that a later run shows none.
- The interval that the Your actions line names, with its source: the form
  takes one hour at the shortest, and a task that Claude sets can run more
  often (https://code.claude.com/docs/en/desktop-scheduled-tasks.md, read
  2026-11-30). Measure the wait of one start record, and what one run uses
  of the owner's plan, against the spend limit (SF-SPEND-LIMIT-1).
- Whether a worker that the command started still runs after the session
  of that run ends (not verified).
- What a run does while the run before it still works: the page lists "the
  previous run was still in progress" as a reason for a skipped run.
- Whether the Claude Desktop app opens by itself when the owner signs in to
  the computer (not verified: the page does not say). If it does not, say
  what the owner sets once, with a source, and use nothing that only one
  operating system has.
- A test that the command and the script templates hold no Windows-only
  path and no call that only one operating system has.
- The Your actions line of the bootstrap, with the exact prompt, in plain
  words, and its test.
