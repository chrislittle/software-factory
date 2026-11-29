# SF-BOOTSTRAP-CI-2: the bootstrap adds no CI result job when the target's CI has more than one pull request workflow

**OPEN.** Filed 2026-11-28 by SF-BOOTSTRAP-1. Kind: code.

> **Open board** | Open work | 60 | **SF-BOOTSTRAP-CI-2** | **A target with two pull request workflows, or a workflow the bootstrap cannot read, gets no CI result job** |

## What it is

SF-BOOTSTRAP-1 adds the `CI result` job to the one workflow that runs on
pull requests. It changes no workflow, and says so in Your actions, when:

- more than one workflow runs on pull requests: a job can need only the jobs
  of its own workflow, so one `CI result` job cannot need them all;
- a workflow uses a shape the bootstrap's reader does not know (flow style
  `jobs: {}`, a tab, a job id line it cannot read).

Then the owner adds the job by hand, and the guard has no `CI result` until
he does. Also, the job the bootstrap adds runs on `ubuntu-latest` with
`pwsh`. A target whose CI uses only its own runners may not allow a
GitHub-hosted runner; that is not handled.

A way for several workflows is not designed: a `CI result` workflow that
starts on `workflow_run` of each one and reads their results, or one job per
workflow that the guard reads together. Either one changes design section 5
first.

## What it must prove

- A design change in `docs/design.md` for several pull request workflows.
- Pester tests: a target with two pull request workflows gets a `CI result`
  that fails when any job of either workflow did not pass (lifted and run
  with success, failure, cancelled, skipped and no result).
- A target whose settings name only its own runners gets a `CI result` job
  on one of them.
