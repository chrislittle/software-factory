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

## Done (2026-12-14)

What changed:

- The list rule is now one pure function, `ConvertFrom-SfPagedList`
  (`src/SoftwareFactory/Private/github/PagedList.ps1`). Each page of
  workflow runs or jobs must hold its list, and the count of items must be
  the `total_count` of GitHub. Anything else is a failed read with a reason.
- The merge proof's reader (`Get-SfMergeProofList`) and the app snapshot's
  reader (`Invoke-SfAppSnapshotRead` with `-PageField`) both ask it. A jobs
  page with no `jobs` field is now a failed read in the app snapshot. The
  pull request's `ciResultRuns` is null, and the app shows Not known.
- The app snapshot's reader also refuses a total that does not match the
  items, as the merge proof's reader did. Both readers now refuse a field
  that is null or not a list. Before, the merge proof's reader could take a
  null `jobs` field with a `total_count` of 1 as one item.
- `schemas/app-snapshot.schema.json`: the description of `ciResultRun` says
  a job named CI result of a workflow run, and that the link is the job's
  page. The shape did not change.
- The comment of the app's `RUN_WORDS` table and the help of the two
  readers say the same. `docs/design.md` section 11 (How the app reads) says
  the rule and names the fixture.

The schema version: `app-snapshot` stays at version 1, with no entry in
`docs/schema-changes.md`. The edit changes a `description` only, so no
document becomes valid or not valid. A bump would make the app's snapshot
source and `Merge-SfSnapshot` refuse every version 1 snapshot for no change
in shape. Earlier description edits kept the version too, but each was in a
pull request that also made or bumped that schema. The skill does not say
which is right, so SF-SCHEMA-DESCRIPTION-VERSION-1 is filed.

Tests:

- `tests/fixtures/paged-list/pages.json`: 15 cases (3 pass, 12 fail), read by
  both readers (AGENTS.md section 1, item 7).
- `tests/unit/PagedList.Tests.ps1`: each case through the pure rule, the
  merge proof's reader and the app snapshot's reader. Only
  `Invoke-SfGitHubCall` is a stand-in, so each reader parses as it does with
  gh. A count proves that every case ran. The reasons are checked exactly.
- `tests/unit/AppSnapshot.Tests.ps1`: the tool, with a jobs page with no
  `jobs` field, writes `ciResultRuns` null and a failed read.
- `tests/js/app-console.test.js`: a pull request whose `ciResultRuns` is
  null shows Not known, and an empty list shows None yet.

Mutation checks (8 applied, 8 caught):

1. No field check at all in the rule: caught (10 failed).
2. A field that is not a list passes: caught (3 failed).
3. No count check: caught (7 failed).
4. No type check of `total_count`: caught (3 failed).
5. No check for no page: caught by the exact reason (1 failed). Without it,
   the type check still refuses the read, so only the reason changes.
6. The app reader ignores a failed rule: caught (12 failed in
   PagedList.Tests.ps1, 1 in AppSnapshot.Tests.ps1).
7. The merge proof reader ignores a failed rule: caught (12 failed).
8. The app shows None yet for a null `ciResultRuns`: caught (the new node
   test).

New item filed: SF-SCHEMA-DESCRIPTION-VERSION-1 (does a change to a
description alone bump the schema version).

Full suite after the merge of main: 4646 passed, 0 failed, 1 skipped; the node tests: 9 files passed.
