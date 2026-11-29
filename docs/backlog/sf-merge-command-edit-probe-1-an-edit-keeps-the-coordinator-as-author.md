# SF-MERGE-COMMAND-EDIT-PROBE-1: measure that an edit from the owner's PC keeps the coordinator as the author of the status comment

**OPEN.** Filed 2026-11-29 by SF-MERGE-COMMAND-1. Kind: probe.

> **Open board** | Stage 2: flows | 14 | **SF-MERGE-COMMAND-EDIT-PROBE-1** | **Not measured: does an edit from the owner's PC keep the routine as the status comment's GitHub App** |

## What it is

The merge command edits the coordinator's status comment from the owner's PC
(PATCH on the comment). The app and the coordinator find the status comment by
its author: the login and the GitHub App of a coordinator source in the
settings file (`performed_via_github_app: claude` for a routine). Whether
GitHub keeps `performed_via_github_app` on a comment after another client
edits it is not measured. If GitHub changed it, the app would show the status
as Not known after each merge, and the coordinator would post a second status
comment.

## What it must prove

- In `factory-sandbox`: a comment that a routine posted is edited with
  `gh api --method PATCH` from a PC. The comment read back after the edit
  still has its `user.login` and its `performed_via_github_app` slug.
- The answer is recorded in `docs/design.md` section 5 (The merge command),
  with its date.
- If GitHub changes the author: the merge command writes no status comment,
  and the coordinator writes the merge record on its next run.
