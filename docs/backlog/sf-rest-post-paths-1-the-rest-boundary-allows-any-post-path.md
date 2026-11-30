# SF-REST-POST-PATHS-1: the REST boundary sends a POST to any repository path, so a POST that merges is not refused

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-GUARD-1 (review). Kind: code.

> **Open board** | Stage 1: pieces | 38 | **SF-REST-POST-PATHS-1** | **The REST boundary allows a POST to any repository path, and a POST to the merges path can merge a branch** |

## What it is

`Invoke-SfGitHubRest` (`src/SoftwareFactory/Private/external/GitHubRest.ps1`)
refuses PUT, so only `Invoke-SfGitHubMergeCall` makes the merge call of a
pull request. It allows POST to any path under `repos/<owner>/<repo>/`.

GitHub's REST interface has a call that merges one branch into another with
a POST: `POST repos/<owner>/<repo>/merges`. That this call works with the
factory's identity, and what it does to a protected branch, is not verified
here. A POST to that path from the factory would merge with no guard.

The coordinator's gate (`tests/unit/CoordinatorNoMerge.Tests.ps1`) proves
only that the coordinator's code calls `Invoke-SfGitHubRest` with a constant
method. It does not check the path. The boundary is the right place for the
rule: one list of the POST paths the factory makes (issue comments, labels,
pull requests, the bootstrap's git data calls), and a refusal for every
other POST path.

## What it must prove

- A Pester test in `GitHubRest.Tests.ps1`: a POST to each path the factory
  makes today is sent, and a POST to `repos/<o>/<r>/merges`, or to any path
  not on the list, is refused before `gh` runs.
- A test that every POST call in `src/` uses a path on the list.
- A mutation for each rule.
- The security pass, since the change is in the external folder.
