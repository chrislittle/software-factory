# SF-CI-CALLED-FILES-1: the guard does not read a reusable workflow or an action that the CI uses

**OPEN.** Filed 2026-12-24 by SF-CI-CONTINUE-ON-ERROR-1. Kind: code.

> **Open board** | Stage 1: pieces | 99 | **SF-CI-CALLED-FILES-1** | **The guard reads the CI workflow file only, so a failed test in a called workflow or an action of the target can count as passed** |

## What it is

The guard reads one file, the CI workflow at the head commit, and refuses a
job with `continue-on-error` in it (SF-CI-CONTINUE-ON-ERROR-1). The steps of a
job can be in another file:

- a job that calls a reusable workflow (`uses: ./.github/workflows/x.yml`).
  A step of that file can have `continue-on-error: true`;
- a step that uses an action of the repository (`uses: ./tools/test`). A step
  of its `action.yml` can have the key too (Metadata syntax,
  `runs.steps[*].continue-on-error`,
  https://docs.github.com/en/actions/reference/workflows-and-actions/metadata-syntax,
  read 2026-12-24 from the page source).

Today the security reviewer is the only control. A called workflow is under
`.github/**`, which always needs the security pass. An action can be in any
folder. A change to it needs the security pass only if the target's settings
name that folder.

Options to weigh:

- the merge proof follows each `uses: ./...` of the CI workflow at the head
  commit, reads that file with the same reader (`Read-SfWorkflowYaml`), and
  the guard refuses the same way;
- the floor of risky paths gets each `action.yml` and `action.yaml`.

A workflow or an action of another repository stays outside the guard. A pin
by commit SHA is the control there. Change `docs/design.md` first.

## What it must prove

- Guard tests: a CI workflow whose called workflow, or whose action in a
  folder outside `.github`, has `continue-on-error: true` on a step is
  refused, or needs the security pass whatever the settings say.
- A called file that could not be read is Not known, never a pass.
- A mutation check of each new rule (CLAUDE.md hard rule 12).
