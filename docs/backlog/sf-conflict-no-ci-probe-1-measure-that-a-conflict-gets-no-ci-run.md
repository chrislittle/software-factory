# SF-CONFLICT-NO-CI-PROBE-1: measure in the sandbox that a pull request with a merge conflict gets no CI run

**OPEN.** Filed 2026-11-29 by SF-CONFLICT-NO-CI-1. Kind: probe.

> **Open board** | Open work | 88 | **SF-CONFLICT-NO-CI-PROBE-1** | **That a pull request with a merge conflict gets no CI run is read in GitHub's page, not measured** |

## What it is

Design section 14.3 rests on GitHub's page
(https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows,
read 2026-11-29): GitHub does not run a `pull_request` workflow while the
pull request has a merge conflict. SF-CONFLICT-NO-CI-1 built the step table
answer for it (no `CI result` and main not merged in gives the main-merge
answer). Its item also asked for one measurement in `factory-sandbox`; no
build session ran it, because a probe needs a pull request with a conflict
in the sandbox.

## What it must prove

- In `factory-sandbox`: a pull request whose branch has a merge conflict with
  `main` gets no `pull_request` run of the CI workflow after a push. The run
  list of the head commit is recorded, with its run ids.
- The same pull request, after the conflict is gone, gets a CI run.
- `docs/design.md` section 14.3 then says "measured", with the date.
