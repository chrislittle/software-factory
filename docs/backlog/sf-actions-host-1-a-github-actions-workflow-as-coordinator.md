# SF-ACTIONS-HOST-1: a GitHub Actions workflow in the target runs the coordinator

**DONE 2026-11-29.** PR: feat/sf-actions-host-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: probe, code and schema.

> **Open board** | Closed since this list was last checked | 1 | **SF-ACTIONS-HOST-1** | 2026-11-29. **A GitHub Actions workflow can run the coordinator with no lock comments, and probes 1, 2, 3 and 5 passed in the sandbox** |

## What it is

Design rule 3 and section 14.5 (decided 2026-11-29 from SF-ARCH-REVIEW-1).
The coordinator host is a choice in the registry. This item proves and
builds the third choice: a GitHub Actions workflow in the target that runs
the same module, with no Azure and no model.

- A third coordinator entry in the catalogue, `to-prove` until the probes
  pass.
- A workflow template that the bootstrap writes. Its concurrency group is
  the lock.
- A parameter of the coordinator entry point, `-Lock none|comments`: the
  workflow uses `none`, the routine uses `comments`.
- The merge call with a GitHub App installation token from an environment
  secret, only where environment secrets have protection (a public
  repository, or GitHub Pro or Team). On a private repository on GitHub
  Free, the owner's merge command stays the merge call (design section
  14.5).
- A `mergeCall` value for this host in the `target-settings` schema, with
  its `schemaVersion` bump.
- Read each page of design section 14.5 again before the build. Whether
  `gh` is on GitHub-hosted runners is not verified: read the runner image's
  software list, or install `gh` in the workflow.
- A pull request that the workflow opens with `GITHUB_TOKEN` gets runs that
  wait for an approval, and a merge pushed with it starts no workflow
  (design section 14.5). Use the App's installation token.
- A Copilot cloud agent assignment needs a user token; an installation token
  does not work. Say in the design what this host does for a Copilot builder.

## What it must prove

The five probes of design section 14.5, in `factory-sandbox`:

1. Each event (a label, a comment, a finished CI run, the schedule) starts
   the workflow from the default branch.
2. Two events at once run one after the other, never together.
3. The coordinator's own writes start no run.
4. A merge at a named commit with the App token from an environment secret
   works; a moved head is refused; CI starts on `main` after the merge.
5. The minutes that one job uses, from Ready to Merged.

Then Pester tests of the template and of `-Lock none`, each with a mutation,
and a flow from Ready to Merged in `factory-sandbox` with the routine off.

Probe 4 needs an environment secret. A private repository on GitHub Free
cannot have one, and every sandbox repository is private (read 2026-11-29,
`factory-sandbox-public` too). So probe 4 waits for the owner: a public
sandbox repository, or GitHub Pro or Team (docs/owner-actions.md, action 7).
The owner puts the App's key in the environment secret himself; the build
session never handles the key. Probes 1, 2, 3 and 5 need no secret and can
run in `factory-sandbox` now.
