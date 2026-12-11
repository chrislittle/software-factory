# SF-ACTIONS-HOST-MERGE-1: the GitHub Actions coordinator makes the merge call with a GitHub App token

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-HOST-1. Kind: probe, code and schema.

> **Open board** | Waiting on the owner | 13 | **SF-ACTIONS-HOST-MERGE-1** | **The GitHub Actions coordinator cannot merge: probe 4 needs a public sandbox or GitHub Pro** |

## What it is

SF-ACTIONS-HOST-1 built the GitHub Actions coordinator and measured probes 1,
2, 3 and 5 of design section 14.5. It did not run probe 4, and it did not
build the merge call on this host. What is left:

- Probe 4: a merge at a named commit with the GitHub App's installation
  token from an environment secret; a moved head is refused; CI starts on
  `main` after the merge. Every sandbox repository is private on GitHub
  Free, so no sandbox can have an environment secret (design section 14.5,
  docs/owner-actions.md action 7). The owner puts the App's key in the
  secret himself; a build session never handles the key.
- A `mergeCall` value for this host in the `target-settings` schema, with
  its `schemaVersion` bump and an entry in `docs/schema-changes.md`. Look at
  the version in the other open branches first.
- The workflow template gets the App token step only where environment
  secrets have protection. On a private repository on GitHub Free, the
  owner's merge command stays the merge call.
- A pull request opened with `GITHUB_TOKEN` gets runs that wait for an
  approval, and a merge pushed with it starts no workflow (design section
  14.5). The coordinator uses the App's installation token for both.
- A Copilot coding agent assignment needs a user token; an installation
  token does not work. Say in the design what this host does for a Copilot
  builder.
- The merge proof reads `commits/<sha>/check-runs` for the CI result
  (`MergeProofGitHub.ps1`). The workflow's token has no `checks`
  permission today, so it needs `checks: read` before it can build the
  merge proof. Check every other read of the merge proof against the
  permissions block too.
- A flow from Ready to Merged in `factory-sandbox` with the routine off.

## What it must prove

- Probe 4 of design section 14.5 passes in a repository where an
  environment secret is protected, and its measurement is in the design.
- Pester tests of the new `mergeCall` value (the reader, the schema, the
  merge command's refusal when this host makes the merge call), each with a
  mutation check.
- One job moves from Ready to Merged in a sandbox with only the GitHub
  Actions coordinator on.

Found again by SF-SECURITY-REVIEW-1 (SR-06), 2026-11-29: the coordinator workflow has no `checks: read`, and the coordinator reads `commits/<sha>/check-runs`. Whether GitHub refuses that read on a private repository is not verified (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

## Added 2026-12-05 (SF-MERGE-IDENTITY-BYPASS-1)

Design section 5, The merge identity, changes the plan for this host: the
coordinator's job never holds a token of the merge GitHub App. It asks the
merge workflow with `workflow_dispatch` (SF-MERGE-WORKFLOW-1), and only the
merge job references the environment `factory-merge`. Probe 4 runs in the
merge job.

## Added 2026-12-11 (SF-CI-RESULT-READ-1)

The merge proof and the coordinator no longer read
`commits/<sha>/check-runs`. They read `actions/runs?head_sha=` and
`actions/runs/<id>/jobs` (design section 5, How the factory reads CI
result). The probe of SF-WORKER-ADMIN-TOKEN-1 measured that these calls
need Actions, read (2026-12-11, design section 5), and the coordinator
workflow has `actions: read`, so it needs no `checks: read`.
That the workflow's token reads them is not measured: this item's flow in
the sandbox measures it.