# SF-ROUTINE-OTHER-ACCOUNT-1: a coordinator routine of a second account cannot read the private factory repository

**OPEN.** Filed 2026-11-29 by SF-QUICK-START-1. Kind: probe and design.

> **Open board** | Open work | 86 | **SF-ROUTINE-OTHER-ACCOUNT-1** | **A Claude team on another GitHub account cannot give its coordinator routine access to the private factory repository** |

## What it is

The coordinator routine reads two repositories: the software-factory
repository and the target (`src/routines/README.md`). A routine reaches a
repository through the Claude GitHub App. GitHub's page lets a person install
an App only on their own account, or in an organization that they own or where
they administer the repository
(https://docs.github.com/en/apps/using-github-apps/installing-a-github-app-from-a-third-party,
read 2026-11-29). So a new owner on another personal account cannot install
the Claude GitHub App on the factory repository.

Also, in one measurement a routine could not use the private factory
repository as a source (HTTP 403 `repo_access_denied`, design section 14.5).

The ways to decide between, each to prove:

- The owner of the factory repository installs the Claude GitHub App on it,
  and the routine of the second account reads it.
- The second account uses its own copy of the factory, and the routine
  prompt names that copy.
- The routine reads a pinned module copy in the target, as the GitHub Actions
  coordinator does (`.factory/module/`), and needs no access to the factory
  repository.

## What it must prove

- A sandbox run: a routine of an account that does not own the factory
  repository runs the coordinator on a target of that account, and the
  record names the way that worked.
- `README.md` and `docs/design.md` say the way that worked, and the
  ReadmeQuickStart test still passes.
