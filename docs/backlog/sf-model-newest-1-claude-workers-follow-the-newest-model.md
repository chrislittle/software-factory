# SF-MODEL-NEWEST-1: a Claude worker follows the newest model of its family by itself

**OPEN.** Filed 2026-12-31 from an owner request. Kind: design, catalogue and code.

> **Open board** | Stage 1: pieces | 3 | **SF-MODEL-NEWEST-1** | **A new Claude model needs a change in each target by hand, and no record says which model a worker used** |

## What is wrong

The factory names one exact version, Claude Opus 5.6, for each Claude work
type. When Anthropic brings a newer model, somebody must change the catalogue,
each registry and each cloud scheduled task. No record of a job names the model
that its worker used.

The owner's rule of 2026-12-30 (it was in SF-MODEL-CHOICE-1):

- No model version is fixed in the factory. The factory uses what the Claude
  account has, and moves up by itself when a newer model comes.
- The owner can lock one exact version. Then the factory never changes it.
- "Newer" stays in the same family. The factory never moves from one family to
  another by itself, because the price and the use differ.

This item takes the part of that rule for the Claude cloud and the decider.
SF-MODEL-CHOICE-1 keeps the rest: the Copilot models, the effort, and the start
scripts on the PC.

## Measured in the sandbox (2026-12-31)

A Claude cloud scheduled task whose model field
(`job_config.ccr.session_context.model`) held the word `opus` was accepted, and
it ran. The log of the session named the model `claude-opus-5-6`, with Claude
Code 2.1.358. So the field takes the name of a family, and Anthropic decides
the version.

Not measured: `sonnet`, `haiku` and `fable` in that field, the day of a real
release, and whether the model selector on claude.ai offers a family name.

## The decision (2026-12-31)

The choice "newest" is the name of the family in the cloud scheduled task. The
factory keeps no list of models, reads no list on a timer, and sends no test
request before a move. What that gives up is in design section 7 (The newest
Claude model). The record must therefore tell the truth: it names the model
that the session used at its start.

## What to build

1. The registry names the choice in the field `model`: "Newest Claude Opus", or
   one exact id. The field is free text already, so the schema does not change.
   The model family rule reads both forms.
2. The claim comment of a cloud worker has a line `Model: <id>`. The factory's
   code reads the id from the log of the session. With no id in the strict form,
   the line says `Model: Not known`.
3. The control panel shows the model asked for and the model used for a job.
   When the model used differs from the job before, one line says so.
4. The decider keeps an exact id until its action installs a Claude Code that
   gives Opus 5.6 for `opus` (SF-DECIDER-ACTION-VERSION-1).
5. The design, the user guide, the owner actions, the setup text of the tasks
   and the architecture say all of this.

## What it must prove

- The family rule gives Claude for "Newest Claude Opus" and for
  `claude-opus-5-6`, and Not known for each near miss.
- Each work type of a Claude cloud scheduled task in the catalogue, the samples
  and the demo data asks for the newest Claude Opus.
- The reader of the session log gives the id of the last answer of the main
  session. It gives Not known for a log that is not there, for two logs, for a
  line that it cannot read, and for each other form of a model name.
- A claim with `Model: Not known` starts the worker as before: the line decides
  nothing.
- In a sandbox run, the claim comment names the model that the log of the
  session names. This shows that the log is there at the moment of the claim.
- The app says "Not known" for a job whose claim has no model line.

## Is the log there at the moment of the claim?

Not proven for a cloud session. What is known on 2026-12-31:

- Claude Code gives the id of the session to each command in
  `CLAUDE_CODE_SESSION_ID`
  (https://code.claude.com/docs/en/env-vars.md, read 2026-12-31).
- The log is `~/.claude/projects/<project>/<session-id>.jsonl`. The page says
  that the form of its lines "is internal to Claude Code and changes between
  versions" (https://code.claude.com/docs/en/sessions.md, read 2026-12-31). So
  a new version can make the line say Not known. It never stops a start.
- Measured on a PC with Claude Code 2.1.358: when a command ran, the log
  already held the message that called it. That session had
  `CLAUDE_CODE_EAGER_FLUSH` set to 1. No page names that variable, and its value
  in a cloud session is not known.
- The prompt of a cloud worker runs the start command in step 4, after the
  download of PowerShell in step 3. So earlier answers of the model are there.

The probe for the sandbox: in a cloud scheduled task with the model `opus`, run
one command that prints if the file for `CLAUDE_CODE_SESSION_ID` is there and
the last model that it names. It must not print the log or another variable.
