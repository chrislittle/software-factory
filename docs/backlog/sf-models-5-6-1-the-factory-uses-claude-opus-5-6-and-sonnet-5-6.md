# SF-MODELS-5-6-1: the factory uses Claude Opus 5.6 and Claude Sonnet 5.6

**OPEN.** Filed 2026-12-30 from an owner request. Kind: catalogue, templates and documents.

> **Open board** | Stage 1: pieces | 40 | **SF-MODELS-5-6-1** | **Claude Opus 5.6 and Sonnet 5.6 are out, and each Claude work type still names version 5.5** |

## What is wrong

The owner said on 2026-12-30 that Claude Opus 5.6 and Claude Sonnet 5.6 are
available, and that the factory must offer them. It was not urgent on that
day. These places name version 5.5:

- the work-type catalogue, its samples and the demo data (`model`);
- the decider workflow, which gives `--model claude-opus-5-5` to its tool;
- the tables of design sections 5 and 7;
- the cloud scheduled tasks of each target, because the model is set in the
  task.

The entry of Copilot code review names the models that GitHub uses. Only
GitHub's page can change that text.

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
