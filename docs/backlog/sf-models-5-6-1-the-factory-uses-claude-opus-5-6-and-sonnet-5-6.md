# SF-MODELS-5-6-1: the factory uses Claude Opus 5.6 and Claude Sonnet 5.6

**OPEN.** Filed 2026-12-30 from an owner request. Kind: catalogue, templates and documents.

> **Open board** | Stage 1: pieces | 2 | **SF-MODELS-5-6-1** | **The factory names Claude Opus 5.6. The three sandbox tasks still have 5.5, and no run shows the new model** |

## What is wrong

The owner said on 2026-12-30 that Claude Opus 5.6 and Claude Sonnet 5.6 are
available, and that the factory must offer them. It was not urgent on that
day. These places name version 5.5:

- the work-type catalogue, its samples and the demo data (`model`);
- the decider workflow, which gives `--model claude-opus-5-5` to its tool;
- the tables of design sections 5 and 7;
- the cloud scheduled tasks of each target, because the model is set in the
  task.

The entry of Copilot code review names four models that GitHub uses. Only
GitHub's page can change that text. (2026-12-31: that page names no model. See
"Built 2026-12-31" below.)

## What to do

- Read Anthropic's model page for the exact ids, and write the date.
- Change each place above. An installed target keeps its own registry until
  its owner updates it (SF-FACTORY-UPDATE-JOB-1).
- Change the model of the three tasks of the sandbox between two jobs, never
  while a job runs.
- SF-MODEL-CHOICE-1 makes the model a real choice from a list of the models
  that are available. After that item, a new version needs no such change.

## What it must prove

- No factory file outside the ledger names a 5.5 model as the one to use,
  except where a page of another company says so.
- A decider run and one run of each cloud task show the new model in their
  logs.
- The family rule still says Claude for the new names, with a test.

## Facts read 2026-12-31

- The ids are `claude-opus-5-6` and `claude-sonnet-5-6`. The 5.5 models are
  still active, so a target that keeps 5.5 is not broken
  (https://platform.claude.com/docs/en/about-claude/model-deprecations.md).
- An id with no date is one fixed version from the 4.6 models on, not an alias
  (https://platform.claude.com/docs/en/about-claude/models/model-ids-and-versions.md).
- Claude Opus 5.6 needs 30-day data retention, unless Anthropic lets the
  organization use it with zero data retention. Without that, the Claude API
  answers with error 400
  (https://platform.claude.com/docs/en/models/opus-5-6/overview).
- Claude Opus 5.6 and Sonnet 5.6 ask for Claude Code 2.1.354 or later
  (https://code.claude.com/docs/en/model-config.md). The pinned action of the
  decider installs 2.1.345: SF-DECIDER-ACTION-VERSION-1.
- The page of Copilot code review names no model. It says "a carefully tuned
  mix of models"
  (https://docs.github.com/en/copilot/concepts/agents/code-review). No file of
  this repository gives a source for the four names that the catalogue had.

## Built 2026-12-31

- The catalogue, the two samples of the registry, the demo data and the table
  of design section 7 name Claude Opus 5.6 for each Claude work type. No work
  type of the catalogue uses a Sonnet model.
- The decider workflow gives `--model claude-opus-5-6`, and design section 5
  says so.
- The entry of Copilot code review says "GitHub chooses the models". Its model
  family stays Not known.
- No schema changed, and the family rule itself did not change.

Tests: the family of the 5.6 names (4 cases that give Claude, 2 that give Not
known), the 5.5 cases kept; each of the four documents names Claude Opus 5.6
and has the words for Copilot code review; the table of design section 7 and
the `--model` of design section 5 agree with the files; the decider test and
two app tests hold the new name.

Mutation checks: 13 applied, 13 caught. The old name in each of the four
documents (4); model names, or one GPT name, for Copilot code review in the
catalogue and the demo data (2); the old id and the alias `opus` in the
decider workflow (2); the old id, the old name and the old review words in the
design (3); the family rule refuses 5.6, and takes other words as a model (2).

## What is left

This item stays open for the live part. It needs the sandbox:

- Change the three cloud scheduled tasks of the sandbox and its registry,
  between the same two jobs. Since SF-MODEL-NEWEST-1, the task holds `opus` and
  the registry holds "Newest Claude Opus" (`docs/owner-actions.md`, action 22).
- One decider run, and one run of each cloud task, show the new model in
  their logs. The decider run also answers SF-DECIDER-ACTION-VERSION-1.
- An installed target keeps the decider workflow and the registry that it has.
  The bootstrap never changes a decider workflow that differs from the
  template. So the sandbox gets the new line in a pull request of its own.
