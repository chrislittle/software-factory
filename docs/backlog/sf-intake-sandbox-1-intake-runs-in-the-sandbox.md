# SF-INTAKE-SANDBOX-1: intake makes one job ticket for each item file in a sandbox run

**OPEN.** Filed 2026-12-16 by SF-INTAKE-1. Kind: probe.

> **Open board** | Stage 1: pieces | 116 | **SF-INTAKE-SANDBOX-1** | **No sandbox run shows that intake makes one job ticket for each item file** |

## What is wrong

SF-INTAKE-1 built intake and proved it with a model of GitHub in
`tests/unit/Intake.Tests.ps1`. The item asked for one sandbox run, and the
build session made none: a builder writes to no repository. Two facts the
code rests on are not verified:

- that the issue list (GET /repos/{owner}/{repo}/issues, state all) shows a
  new issue at once. If it shows it late, a run right after the run that
  made the job ticket could make a second one;
- whether the coordinator workflow's `GITHUB_TOKEN` keeps the labels of a
  new issue. GitHub's page says labels are "silently dropped" for a user
  with no push access (https://docs.github.com/en/rest/issues/issues, read
  2026-12-16). The code adds a dropped label with the label writer, so a
  drop costs one more call.

The review of SF-INTAKE-1 (2026-12-16) added two more facts that are not
verified:

- that an issue in the issue list has `user.login` and the key
  `performed_via_github_app`, as a comment does. Intake reads them to see
  that the coordinator wrote an issue with no `factory:` label. They were
  measured on comments only (2026-11-29). An issue without them is Not
  known, so intake makes no job ticket for its item file;
- that the `workflow_run` event of a finished CI run has no top-level
  `issue` and no top-level `pull_request`. The coordinator workflow then
  gives the run the issue `none`, and the run does intake (design section
  14.5).

## What it must prove

- In `factory-sandbox-public`, on the GitHub Actions host: two OPEN item
  files and one DONE item file on `main`; one coordinator run with the
  issue `none` makes exactly two job tickets at To sort, each with the path
  of its item file in its text; a second run right after it makes none.
- The run records whether the new issue came back with its label.
- The run records the `user` and `performed_via_github_app` fields of the
  new issue in the issue list, and the run log of a `workflow_run` run
  shows the issue `none`.
- If the list showed a new issue late, a new item holds the fix.
