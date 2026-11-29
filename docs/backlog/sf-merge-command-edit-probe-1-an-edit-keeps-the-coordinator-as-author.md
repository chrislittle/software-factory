# SF-MERGE-COMMAND-EDIT-PROBE-1: measure that an edit from the owner's PC keeps the coordinator as the author of the status comment

**DONE 2026-11-29.** PR: fix/sf-merge-command-1-sandbox-proof.

> **Open board** | Closed since this list was last checked | 1 | **SF-MERGE-COMMAND-EDIT-PROBE-1** | 2026-11-29. **An edit from the owner's PC kept the routine as the status comment's author** |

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

## Done (2026-11-29)

Measured in `factory-sandbox` on 2026-11-29, in the SF-MERGE-COMMAND-1
sandbox proof (job ticket 35). A routine posted the status comment (id
7256531482): `user.login` the owner, `performed_via_github_app` `claude`,
created 13:25:48Z. The merge command, run from a PC, edited it with
`gh api --method PATCH` at 13:26:56Z. Read back after the edit, the comment
still had the same `user.login` and `performed_via_github_app` `claude`, and
the new body. So the app and the coordinator still find it as the
coordinator's status comment. The fact is in `docs/design.md` section 5 (The
merge command), with its date. No code changed; no mutation applies.