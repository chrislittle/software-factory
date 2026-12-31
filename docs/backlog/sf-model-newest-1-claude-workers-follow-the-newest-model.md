# SF-MODEL-NEWEST-1: a Claude worker follows the newest model of its family by itself

**DONE 2026-12-31.** PR: feat/sf-model-newest-1-claude-workers-follow-the-newest-model. Filed 2026-12-31 from an owner request. Kind: design, catalogue and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-MODEL-NEWEST-1** | 2026-12-31. **A Claude cloud worker follows the newest Opus by itself, and the job panel shows the model asked for and the model used** |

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

Not proven for a cloud session. On a PC, the log already held the message that
called the command. SF-MODEL-CLAIM-PROBE-1 has the facts and the probe. If the
log is not there, the claim says `Model: Not known`, and the worker starts as
before.

## Done (2026-12-31)

**What changed.**

- The catalogue, the samples and the demo data ask for "Newest Claude Opus" for
  each of the five work types that a Claude cloud scheduled task runs. The model
  family rule reads "Newest Claude <Family>" and an exact id. The schema
  `work-types` did not change: its field `model` is free text.
- The claim comment of a cloud worker has a last line `Model: <id>` or
  `Model: Not known`. The code reads the id from the log of the session
  (`Read-SfSessionModel`). The line decides nothing.
- The app snapshot is version 4. Each event of a worker has `model`.
- The job panel has **Models**: asked for and used, for the newest worker of
  each kind. One line says that the model changed since the job before. The
  line of each worker in What happened to this job names its model.
- The decider keeps the exact id `claude-opus-5-6`. The newest release of its
  action installs Claude Code 2.1.345, and `opus` gives Opus 5.6 from 2.1.354
  (SF-DECIDER-ACTION-VERSION-1).
- The design, the user guide, the architecture, the owner actions and the setup
  text of the tasks say this.

**Tests.** `SessionModel.Tests.ps1` (new), `ModelFamily.Tests.ps1`,
`CloudWorkerStart.Tests.ps1`, `CopilotAgentStart.Tests.ps1`,
`AppJobEvents.Tests.ps1`, `AppSnapshot.Tests.ps1`, `app-one-job.test.js`,
`app-data.test.js`, `app-server.test.js`, `app-honest.test.js` and
`app-review-1.test.js`. One fixture, `tests/fixtures/claude-model-ids.json`,
holds the module, the schema and the page to one form of a model id.

**Mutation checks.** 81 applied, 81 caught. On the first run, five of them survived. Five rules got a missing test, and each of the five was then caught.

**Found on the way.** The first full suite refused a made-up id in the new test
file. The tests now use the ids that the repository allows.

**Review of f16afb23.** No defect in the code. Four text findings, each fixed:

- Owner action 22 changed only the tasks. It now changes the registry of the
  target too. The design, the user guide, the agent guide, the setup text of the
  tasks, SF-MODELS-5-6-1 and SF-MODEL-CLAIM-PROBE-1 say the same.
- The design and SF-MODEL-CHOICE-1 now say that the test before a move and the
  limit "between two jobs" were a proposal of the maintainer, not a decision of
  the owner.
- The design now says that "newest" covers only the cloud scheduled task, and
  that Claude Managed Agents needs an exact id.
- The setup text of the tasks now describes the line `Model:`.

**Not proven here.**

- That a cloud session has its log at the moment of the claim:
  SF-MODEL-CLAIM-PROBE-1. So the sandbox sentence of "What it must prove" is
  open there.
- A session that Claude Code moves to another model after its start:
  SF-MODEL-SWITCH-RECORD-1.
- The words `sonnet`, `haiku` and `fable` in a task, and the day of a real
  release. The setup text of the tasks says that they are not measured.
