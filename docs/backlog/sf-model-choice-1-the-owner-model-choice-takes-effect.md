# SF-MODEL-CHOICE-1: the model of a work type is only text, so the owner's choice of model takes effect nowhere

**OPEN.** Filed 2026-11-30 from the app review of what the owner can set. Kind: design, schema and code.

> **Open board** | Stage 1: pieces | 18 | **SF-MODEL-CHOICE-1** | **Changing the model of a work type, for example to Claude Fable 5.2, changes a label and nothing else** |

## What is wrong

The work-type registry's `model` field is free text
(`schemas/work-types.schema.json`, `model`). No code in
`src/SoftwareFactory` reads it. The step that starts a worker reads only the
entry's key and its start script, and the start record has no model line.
No start script exists yet (SF-WORKTYPE-SCRIPTS-1), and the agent templates
that the bootstrap writes have no `model:` line. There is no effort field at
all: the catalog writes "effort Max" inside a product's text, and design
section 4a asks for a planner "at high effort".

So the app's Model column shows a wish as a fact. An owner who sets a builder
to Claude Fable 5.2 changes nothing.

## How each tool takes a model (read 2026-11-30 by the review's fetch agent; each page to be read again by the builder)

- Claude Code on the PC: the agent file's `model` front matter, or
  `claude --model` and `--effort` (code.claude.com/docs/en/sub-agents,
  code.claude.com/docs/en/cli-reference).
- A Claude cloud scheduled task: the model is chosen in the task's settings
  on the web; no model parameter is documented for a fire
  (code.claude.com/docs/en/routines). Not verified further.
- GitHub Copilot cloud agent: a model at assignment, through the REST or
  GraphQL assignment call (docs.github.com, Changing the AI model for
  Copilot cloud agent). With no choice, Auto is used.
- GitHub Copilot CLI: SF-COPILOT-CLI-1 measured that an organization
  administrator setting fixed the model.

## What it must prove

- The design first: `model` and `effort` are fields of each work type, from
  an allowed list for each product, and complexity (SF-JOB-FACTS-1) can pick
  a different model and effort.
- The schema change with a `schemaVersion` bump, samples and a
  docs/schema-changes.md entry.
- Each start script hands the model and effort to its tool, with a test
  that a changed registry entry changes the call.
- The start or end record names the model actually used, and the app shows
  "asked for" next to "used". A model that no record shows is Not known.
- Until the start scripts pass the model, the app says on the Work types
  screen that the factory does not use the model yet (SF-APP-HONEST-1).
- A sandbox run with a builder set to a model other than the default, and
  the record shows that model.

## Where the model goes in (2026-11-30, SF-WORKTYPE-SCRIPTS-1)

SF-WORKTYPE-SCRIPTS-1 set the contract of the scripts (design section 7,
How a worker starts) and left the place for the model:

- the input document of a script (schema `worker-script-input`,
  `New-SfWorkerScriptInput`) gets the model and the effort, with version 2;
- the result document (schema `worker-script-result`) gets the model that
  the worker used, with version 2;
- each place hands the model to its tool in its own item:
  SF-WORKER-START-PC-1 (`claude --model`), SF-WORKER-START-GITHUB-1 (the
  `model` field of the assignment call) and SF-WORKER-START-CLOUD-1 (the
  model is set in the task on the web; the page gives no model field for a
  fire or an event, read 2026-11-30).

## Measured outside the sandbox (2026-12-16, SF-OUTSIDE-FINDINGS-1)

Another session chose the model of the Copilot cloud agent at assignment,
and recorded it in issue 128 of this repository. The REST call
`POST repos/<owner>/<repo>/issues/<n>/assignees` with the field
`"agent_assignment": {"model": "<model>"}` ran with `gpt-6.1-sol` and with
`gemini-4-carbon`. The run log of each session named the model it used.
In Git Bash the endpoint is given with no leading slash. It is not
measured in the sandbox, and it is not yet in the factory's call.

## The owner's decisions (2026-12-16)

1. The owner picks a model only from the models the tool really offers,
   never from a fixed list in the factory. A chosen model is checked before
   use, so it never fails in the middle of a job.
2. The list is read for each tool: the lists of Copilot CLI, the Copilot
   cloud agent and Claude can differ. For GitHub Copilot the official route
   is the list-models call of the Copilot SDK (ModelInfo has Policy.State
   and Billing; pages read 2026-12-16). The fallback is a guided step in
   which the owner opens the /model picker of the CLI. The picker shows the
   groups Recommended, New, Other and Unavailable, a default mark, Retiring
   marks and the credits for each 1M tokens (seen on the owner's screen
   2026-12-16). The factory never uses the undocumented models endpoint of
   api.githubcopilot.com.
3. The app lets the owner pick only from the list. It shows recommended,
   new, retiring and the cost where known, and it warns ahead when a chosen
   model is marked Retiring.
4. At setup, each chosen model gets one small test request, so a refused
   model shows before any job. The measurement of that request is a sandbox
   step.
5. The start or end record names the model that was used. The app shows
   "asked for" next to "used". A mismatch makes the job wait for the owner
   with a plain reason. This is a backstop only.
6. `effort` is a field too.

## Paused 2026-12-16

The owner paused this item on 2026-12-16 under the scope freeze (design
section 14.10), until the first run from start to end. The item stays
OPEN. The branch `feat/sf-model-choice-1-model-reaches-tool` holds the work
in progress. **It is not green:** the new tests were written first, and
part of the code is not written yet. The full suite was not run, and no
mutation check was made.

### Measured on the owner's PC, 2026-12-16 (no prompt sent, nothing spent)

**Probe A, the ACP mode of GitHub Copilot CLI 1.0.128: it works with no
person.** A script started `copilot --acp` with no window and a time limit,
sent `initialize` and `session/new` over standard input, read the answers
and ended the process.
- `initialize` answered with `agentInfo.version` 1.0.128 and the auth method
  `copilot-login`. The sign-in of the CLI was used; no new sign-in.
- `session/new` answered with `sessionId`, `models`, `configOptions` and
  `modes`. `models.currentModelId` was `claude-sonnet-5.5` (the default).
  `models.availableModels` held 22 entries: `auto` (no `_meta`) and 21
  models, each with `modelId`, `name`, `description` (for example
  "Powerful · Medium cost") and `_meta` with `copilotUsage` (a multiplier:
  `1x`, or `0.33x` for `claude-haiku-4.5`), `copilotEnablement` (all
  `enabled`) and `copilotPriceCategory` (`low`, `medium`, `high`,
  `very_high`).
- The public model ids in the list: `claude-sonnet-5.5`, `claude-sonnet-5`,
  `claude-haiku-5.5`, `claude-haiku-4.5`, `gpt-6.2-sol`, `gpt-6.1-sol`,
  `gpt-6.1-terra`, `gpt-6-sol`, `gpt-6-luna`, `gpt-5.6-sol`, `gpt-5.6-luna`,
  `gpt-5.3-codex`, `mai-code-2`, `mai-code-2-flash`, `mai-code-1.1-flash`,
  `gemini-4-neon`, `gemini-4-hydrogen`, `gemini-4-carbon`, `grok-4.7`. Two
  more entries have a name that says "Internal only"; their ids are left
  out here.
- `configOptions` held `mode`, `model` (the same list as `availableModels`),
  `reasoning_effort` (current `medium`; options low, medium, high, xhigh,
  max for the default model) and `allow_all`.
- **No Retiring mark, no picker group and no credits for each 1M tokens**
  are in the ACP answer. Those are in the picker and, by the SDK page, in
  ModelInfo.Policy.State and Billing.
- **The effort levels differ by model.** One `session/set_config_option`
  with `configId` `model` for each model answered the options of that
  model: `gpt-6.1-sol` low, medium, high, xhigh, max (default medium);
  `gemini-4-carbon` low, medium, high (default medium); `grok-4.7` low,
  medium, high, xhigh (default high); `claude-haiku-4.5` no
  `reasoning_effort` option at all. `session/close` answered `{}`.
- Side effects: the saved settings of Copilot CLI did not change
  (`~/.copilot/config.json` was last written 2026-11-06). Each
  `session/new` was saved in the CLI's own session store. The process
  ended; nothing was left running. When standard input closed, the CLI
  wrote one line to standard error ("ACP output did not drain before the
  connection closed").

**Probe B, the Copilot SDK from a Node.js script: not tried.** It needs a
package download from npm, and a download needs the owner's approval in the
conversation. Probe A already gave the list.

**Flags read from the help on the PC, 2026-12-16:**
- `copilot --help` (1.0.128): `--model <model>` ("use 'auto' to let Copilot
  pick"), and **`--reasoning-effort <level>`** with the values none,
  minimal, low, medium, high, xhigh, max. There is no `--effort` flag.
  `--output-format json` gives JSONL.
- `claude --help` (Claude Code 2.1.346): `--model <model>` (an alias or a
  full name) and `--effort <level>` (low, medium, high, xhigh, max). Claude
  Code has no command that lists models. It has `--fallback-model`, which
  can change the model during a run: the factory must never pass it.

### What the branch holds (not finished)

- `schemas/work-types.schema.json` version 4: optional `modelId` (the id
  the tool takes) and `effort`; neither is allowed for `anthropic-cloud`.
  The reader reads versions 1 to 4, and refuses a version 1 to 3 document
  that has either field. The samples and the bootstrap catalogue say
  version 4; the samples give the Copilot CLI builder `gpt-6.1-sol`, effort
  `high`.
- `schemas/model-list.schema.json` version 1 and its sample.
- `Private/registry/ModelChoice.ps1`: `Get-SfWorkTypeModelAsk`,
  `Get-SfToolEffortLevel`, `Get-SfWorkTypeModelTool`, `ConvertFrom-SfModelList`,
  `Test-SfWorkTypeModelChoice` (ok, refused, Not known, Retiring warning),
  `New-SfAcpRequest`, `ConvertFrom-SfCopilotAcpModelList`, `Get-SfCopilotModelList`.
- `Private/external/ModelListProcess.ps1`: `Invoke-SfCopilotAcpModelRead`
  (the probe A sequence, with no window and fixed time limits).
- The model family rule reads `modelId` before `model`.
- The start record writes "Model: <id>" and "Effort: <level>" (or the
  words of the tool's default); its reader gives `model`, `effort` and
  `modelKnown`; the workers of a job carry them; the coordinator's
  start-worker step passes the entry's values.
- `schemas/worker-script-input.schema.json` version 2 (`model`, `effort`).
- `tests/unit/ModelChoice.Tests.ps1`: 86 tests, written first. At the last
  run 41 failed, for the parts below that have no code yet.

### What is not done

- `New-SfWorkerScriptInput` (version 2 when a model or an effort is asked
  for, else version 1), the readers that move version 1 to version 2, and
  the input samples at version 2; `WorkerScripts.Tests.ps1` must pass the
  model to its sample records.
- `Get-SfPcWorkerCommand` with `--model`, `--effort` (Claude Code) and
  `--model`, `--reasoning-effort` (Copilot CLI); the PC start script passes
  them, and refuses an effort that Claude Code does not take.
- `Add-SfCopilotAgentAssignee -Model` (`agent_assignment.model`); the start
  script of the Copilot cloud agent refuses an effort.
- The small test request: `Get-SfModelAnswerCommand`, `ConvertFrom-SfModelAnswer`,
  `Test-SfModelAnswer` (through `Invoke-SfPcToolCommand`); never sent by a
  test or by the builder.
- The tools `Update-SfModelList.ps1` and `Test-SfModelChoice.ps1`.
- Existing tests that say registry version 3 (Registry, Schemas, Bootstrap
  and others) need the new version.
- `docs/design.md`, `docs/architecture.md`, `docs/user-guide.md`,
  `docs/agent-guide.md`, `docs/owner-actions.md`, `docs/schema-changes.md`
  and the app's Work types screen: not changed yet.
- The parts to file as their own items when the work starts again: the app
  picker; the model the worker used (each tool's output) and the
  "asked for" and "used" display; the step table wait on a mismatch
  (`src/SoftwareFactory/Private/steps/` belonged to another branch); the
  Claude Code list; the Copilot cloud agent list; the Copilot SDK list; the
  check at each start; model and effort by complexity; the sandbox run of
  the small test request; the sandbox run with a model other than the
  default.
