# SF-MERGE-WORKFLOW-1: the merge workflow is the one job that holds the merge GitHub App's token, and every host asks it to merge

**OPEN.** Filed 2026-12-05 by SF-MERGE-IDENTITY-BYPASS-1. Kind: code, schema and probe.

> **Open board** | Stage 1: pieces | 103 | **SF-MERGE-WORKFLOW-1** | **No part can merge after the merge identity ruleset is on: the merge workflow and the merge command's request to it are not built** |

## What it is

Design section 5, The merge identity, decides that one job holds a token of
the merge GitHub App: the merge job of `.github/workflows/factory-merge.yml`
on the default branch, with the environment `factory-merge`. Every host asks
that job to merge with `workflow_dispatch`. None of it is built.

What happens now: when the owner makes the ruleset with "Restrict updates"
(docs/owner-actions.md, action 14, part D), GitHub refuses the merge call of
the merge command, which uses the owner's account (not measured). Then no
part of the factory can merge. That is why part D waits for this item on a
real target.

What to build:

- The merge workflow template, written by the bootstrap: `on:
  workflow_dispatch` with the inputs job and pull request; one job with
  `environment: factory-merge`; `concurrency` of one merge at a time; the
  token step (`actions/create-github-app-token`, pinned by its full commit
  SHA) for the target only; then the merge command from the module copy on
  the default branch. The inputs go to the command through environment
  variables, never through `${{ }}` in a `run:` line. The job checks out
  nothing of a job branch, and runs no model.
- The job's first step, before the token step: it refuses to run unless
  its commit (`GITHUB_SHA`) is the current head of the default branch, or
  the commit of the factory pin. A re-run "will also use the same
  `GITHUB_SHA` (commit SHA) and `GITHUB_REF` (git ref)" as the first run,
  up to 30 days later (GitHub, Re-running workflows and jobs, read
  2026-12-05). Without this step, a re-run of an old run gets the
  key with an old merge workflow and an old guard.
- A `mergeCall` value for the merge workflow in the `target-settings`
  schema, with its `schemaVersion` bump and its entry in
  `docs/schema-changes.md`. Look at the version in the other open branches
  first (SF-TEST-RECORD-WRITER-1 takes version 6).
- The merge command on the PC: with that value, it sends the dispatch and
  holds no token of the App. It then reads the run and the pull request, and
  never sends a second dispatch blind.
- The coordinator: with that value, the GitHub Actions coordinator sends the
  dispatch with `GITHUB_TOKEN` (design section 14.5 says a dispatch made with
  `GITHUB_TOKEN` starts a run). This replaces the App token in the
  coordinator's job (SF-ACTIONS-HOST-MERGE-1). The cloud scheduled task
  coordinator sends it only if a probe shows that the cloud proxy lets the
  POST through.
- The bootstrap's Your actions line points at docs/owner-actions.md,
  action 14.

## What it must prove

- Pester tests: the workflow template (the environment, the pinned token
  action, no `${{ }}` in a `run:` line, no checkout of a job branch); the new
  `mergeCall` value in the reader and the schema; the merge command's
  dispatch, with no merge call of its own; each with a mutation check.
- The sandbox probe of SF-MERGE-IDENTITY-BYPASS-1 passes with this workflow:
  the merge job merges a pull request that the guard allows, and refuses one
  that it does not.
- A dispatch of the workflow on a job branch gets no key (the branch rule of
  the environment), measured.
- A dispatch on a tag named `main` gets no key, measured. For a workflow
  dispatch, `GITHUB_REF` is the "Branch or tag that received dispatch"
  (GitHub, Events that trigger workflows, read 2026-12-05).
- A re-run of an old merge run, after main moved, stops at the first step
  and gets no token, measured. A Pester test of the template holds the
  step before the token step, with a mutation check.
- Added 2026-12-15 by the build: a dispatch with the `GITHUB_TOKEN` of the
  GitHub Actions coordinator (`actions: write`) starts the merge workflow;
  the run of a dispatch has the `head_sha` of the head of the default
  branch and the `display_title` of its `run-name`; and the merge GitHub
  App can edit the coordinator's status comment. Each is measured in the
  sandbox. The design takes each as true and says that it is not measured.
