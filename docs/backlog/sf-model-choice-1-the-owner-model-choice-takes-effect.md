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
  SF-MODEL-NEWEST-1 builds this for a worker in the Claude cloud.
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

The owner wants no model version written in the factory. When a newer model
comes, the factory uses it by default. The owner can lock one exact version. The
factory never moves from one family to another by itself.

**A proposal that is withdrawn.** The first text of this part also had a list
"What to build". It said that the factory tests a new model one time first,
keeps the old one if that test fails, and changes the model only between two
jobs. The owner did not ask for that. It was a proposal of the maintainer, and
the maintainer withdrew it on 2026-12-31 for the Claude cloud. No owner decision
was reversed. Without that test, a new version that does not work for the
account can make each cloud worker fail until the owner locks an exact id
(design section 7, The newest Claude model).

**SF-MODEL-NEWEST-1 has the part for the Claude cloud and the decider**
(2026-12-31). A Claude cloud scheduled task takes the name of a family, and
Anthropic decides the version. So that part needs no list of models and no test
request. This item keeps:

- the models of GitHub Copilot, and how the factory finds the newest one;
- the effort of each work type;
- the start scripts on the PC. The Claude work types on the PC still name Claude
  Opus 5.6. Claude Code on the PC takes the same family names in `--model` and in
  the agent file (https://code.claude.com/docs/en/model-config.md, read
  2026-12-31), and its version decides what a name gives;
- the work types that use the Claude API or Claude Security. The Claude API has
  no family name that moves
  (https://platform.claude.com/docs/en/about-claude/models/model-ids-and-versions.md,
  read 2026-12-31).

Facts for a list of models, if a later part needs one:

- `GET /v1/models` gives the models with the newest first. The example uses an
  API key, and the page names no other sign-in for Anthropic's own API. Each
  model has a field `line` (such as `opus`) and a field `lifecycle`
  (https://platform.claude.com/docs/en/api/models/list, read 2026-12-31).
- The Claude Agent SDK documents `supportedModels()`
  (https://code.claude.com/docs/en/agent-sdk/typescript.md, read 2026-12-31).
  That it works with the token of a Claude subscription is not verified.

What it must prove, for this part:

- A newer model of the same family becomes the model of the next worker.
- A newer model of another family changes nothing.
- A named version stays when a newer one comes.
- A list that cannot be read is Not known and changes nothing.
