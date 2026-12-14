# SF-APP-CI-READ-WORDS-1: the app reads a jobs page with no jobs field as no CI result job, not as a failed read

**DONE 2026-12-14.** PR: fix/sf-app-ci-read-words-1. Filed 2026-12-11 by SF-CI-RESULT-READ-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-CI-READ-WORDS-1** | 2026-12-14. **The app shows Not known when GitHub gives a jobs page with no jobs field, by the same list rule as the merge proof** |

## What it is

The app's paged read (`AppSnapshotGitHub.ps1`, the helper that reads a
page field) takes a page with no field as a page with no items. So when
GitHub gives a jobs page with no `jobs` field, the app shows the run as
having no `CI result` job yet. That turns a read it could not use into an
answer (CLAUDE.md hard rule 13). The guard and the coordinator read through
`Get-SfMergeProofList`, which throws on such a page, so only the app shows
this.

Also, the description of `ciResultRun` in
`schemas/app-snapshot.schema.json` still says "One check run named CI
result". Since SF-CI-RESULT-READ-1 it is a job of a workflow run, and its
link is the job's page. The shape did not change.

Both were found by the review of SF-CI-RESULT-READ-1.

## What it must prove

- A node or Pester test: a jobs page with no `jobs` field gives a failed
  read in the app snapshot, and the app shows Not known; a mutation check.
- The schema description says a job of a workflow run, with the
  `schemaVersion` rule of the schemas-and-contracts skill followed.
