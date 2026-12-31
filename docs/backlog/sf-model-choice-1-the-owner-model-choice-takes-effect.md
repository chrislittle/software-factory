# SF-MODEL-CHOICE-1: the model of a work type is only text, so the owner's choice of model takes effect nowhere

**OPEN.** Filed 2026-11-30 from the app review of what the owner can set. Kind: design, schema and code.

> **Open board** | Stage 1: pieces | 40 | **SF-MODEL-CHOICE-1** | **Changing the model of a work type, for example to Claude Fable 5.2, changes a label and nothing else** |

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
- The effort of Copilot code review is a choice of the owner (The owner's
  decision, below).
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

## The owner's decision on Copilot review levels (2026-12-30)

The effort level of Copilot code review is a choice of the owner, as the
model is. The review bake-off informs the choice and never makes it. What
this item must build for it:

- The choices are Lite, Balanced, Max and Adaptive, GitHub's own names.
- The catalogue entry is Copilot code review. Its name and its product no
  longer say Max, because Max is one choice. The samples, the demo data and
  the table of design section 7 change with it.
- The app shows GitHub's estimate beside each level. For one review it is
  about $0.25 at Lite, $1.50 at Balanced and $10 at Max. GitHub gives no
  estimate for Adaptive, and the app says so.
- Adaptive can choose Max. So a review at Adaptive counts against the
  owner's monthly limit of paid reviews (`paidReviewsPerMonth`), whose
  description names only Max today.
- The record names the level that the review used, beside the level that the
  owner chose.
- How the level reaches GitHub is to prove. GitHub's page describes settings
  of the repository and the organization. It was not checked for a level in
  the request for one review. If only a setting exists, the app tells the
  owner where to set it, and the readiness check reads it if GitHub lets it.

Source: https://docs.github.com/en/copilot/concepts/agents/code-review, read
2026-12-30.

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

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

**Paused.** On 2026-12-16 the owner restated the scope freeze (design section 14.10): no new part starts until SF-FLOWS-1 records one end-to-end run. This item is paused under the freeze. Its branch stays. The work continues when the freeze ends, or when the owner says so.

## The owner's rule of 2026-12-30: find the models, and move up by itself

The owner wants the factory to find the Claude models of the owner's account, as
the Copilot list does, with no model written in the code. When a newer model
comes, the factory uses it by default.

What to build:

- The setting names a family (for example Opus or Sonnet) and the choice "the
  newest". "The newest" is the default. The owner can name one exact version,
  and then the factory never changes it.
- "Newer" stays in the same family. The factory never moves from one family to
  another by itself, because the price and the use differ.
- A change takes effect only between two jobs. The factory tests the new model
  one time first. If that test fails or cannot run, the old model stays, and the
  app says so.
- The app shows the model in use, and says when it changed.

Ways to find the models. Read the pages and measure before the choice:

- The Claude API has a list of models, `GET /v1/models`, with the newest first
  (https://platform.claude.com/docs/en/api/models/list, read 2026-12-30). If the
  sign-in of a Claude subscription can read it is not verified. The decider has
  such a sign-in, not an API key.
- Claude Code has names for the newest model of a family (the facts below). The
  decider can use such a name with no list. Not measured.
- The model of a cloud scheduled task is a field of the task (design section 7).
  If that field takes such a name, or if a program of the factory can change it,
  is not verified. If neither works, the app tells the owner what to change.

Facts for this choice, read 2026-12-31 by SF-MODELS-5-6-1:

- Claude Code has names that move with time. On the Anthropic API, `opus`
  gives Opus 5.6 and `sonnet` gives Sonnet 5.6 today, and the page says that
  aliases "update over time"
  (https://code.claude.com/docs/en/model-config.md). The version of Claude
  Code decides what an alias gives: before 2.1.354, `opus` gives Opus 5.5. So
  an alias in the decider follows the pinned action, not the day of the
  release. SF-MODELS-5-6-1 used no alias. This item decides it.
- A full id, such as `claude-opus-5-6`, is one fixed version and never moves
  (https://platform.claude.com/docs/en/about-claude/models/model-ids-and-versions.md).
- The Claude Agent SDK documents `supportedModels()`, which "Returns available
  models with display info"
  (https://code.claude.com/docs/en/agent-sdk/typescript.md). That it works
  with the token of a Claude subscription is not verified.
- The example of `GET /v1/models` uses an API key, and the page names no other
  sign-in for Anthropic's own API. Each model in the answer has a field `line`
  (such as `opus`) and a field `lifecycle`
  (https://platform.claude.com/docs/en/api/models/list).

SF-MODELS-5-6-1 comes first: it moves the factory to the versions of today.

What it must prove, for this part:

- A newer model of the same family in the list becomes the model of the next
  job, and never of a job that runs.
- A newer model of another family changes nothing.
- A named version stays when a newer one comes.
- A failed test of the new model keeps the old one, with a line for the owner.
- A list that cannot be read is Not known and changes nothing.
