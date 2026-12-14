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
- The app snapshot's reader now checks the item count against
  `total_count`, as the merge proof's reader did. Before, it did not check
  the count, so a read cut short gave a shorter list.
- The app snapshot's reader no longer drops a null item from a page of
  workflow runs or jobs. The item goes on to the CI result read. A null
  workflow run fails the read with "GitHub gave a workflow run with no id."
  A null job makes `Get-SfCiResultJobList` give no list, and the app shows
  the CI result runs "in a form that the app cannot read".
- Both readers now refuse a field that is null or not a list. Before, the
  merge proof's reader could take a null `jobs` field with a `total_count`
  of 1 as one item.
- The comment of the app's `RUN_WORDS` table and the help of the two
  readers say a CI result run is a job of a workflow run. `docs/design.md`
  section 11 (How the app reads) says the rule and names the fixture.

Not done here: the description of `ciResultRun` in
`schemas/app-snapshot.schema.json` still says "One check run named CI
result". The first build changed it and kept version 1. The review found
that this breaks CLAUDE.md hard rule 1 as written: any change to a schema
bumps `schemaVersion`. So this branch leaves the schema as main has it.
SF-SCHEMA-DESCRIPTION-VERSION-1 decides whether a description-only change
bumps the version, and then fixes this description.

Tests:

- `tests/fixtures/paged-list/pages.json`: 15 cases (3 pass, 12 fail), read by
  both readers (AGENTS.md section 1, item 7).
- `tests/unit/PagedList.Tests.ps1`: each case through the pure rule, the
  merge proof's reader and the app snapshot's reader. Only
  `Invoke-SfGitHubCall` is a stand-in, so each reader parses as it does with
  gh. A count proves that every case ran. The reasons are checked exactly.
- `tests/unit/AppSnapshot.Tests.ps1`: the tool, with a jobs page with no
  `jobs` field, writes `ciResultRuns` null and a failed read. The CI result
  read itself must fail with the paged-list reason at the jobs page.
- `tests/js/app-console.test.js`: a pull request whose `ciResultRuns` is
  null shows Not known, and an empty list shows None yet.

Mutation checks (10 applied, 10 caught):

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
9. The app reader does not call the shared rule, and the pages pass as
   items: caught (2 failed in AppSnapshot.Tests.ps1, the new test on the
   paged-list reason).
10. The app reader does not call the shared rule, and reads the field as
    before this item: caught (1 failed in AppSnapshot.Tests.ps1).

New item filed: SF-SCHEMA-DESCRIPTION-VERSION-1 (does a change to a
description alone bump the schema version). It also fixes the
`ciResultRun` description.

## Review findings (2026-12-14)

- MUST FIX: the description edit in `schemas/app-snapshot.schema.json` kept
  version 1, which breaks hard rule 1 as written. Fixed: the schema is as
  main has it. The description fix is in SF-SCHEMA-DESCRIPTION-VERSION-1.
- The Done section did not say that the app reader now checks
  `total_count` and passes null items on. Fixed: it says both, with what a
  null run and a null job give.
- The new AppSnapshot test still passed with the shared call taken out of
  the app reader: the read failed later, on a run with no id. Fixed: the
  test asserts the paged-list reason of the read. Mutations 9 and 10 show
  it fails.

Full suite after the review fixes and the merge of main (860de82): 4733 passed, 0 failed, 1 skipped; the node tests: 9 files passed.
