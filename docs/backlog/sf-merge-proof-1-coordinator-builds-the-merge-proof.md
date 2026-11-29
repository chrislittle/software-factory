# SF-MERGE-PROOF-1: the coordinator builds the merge proof from GitHub, so the guard has something to read

**DONE 2026-11-29.** PR: feat/sf-merge-proof-1. Filed 2026-11-28 by SF-GUARD-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-MERGE-PROOF-1** | 2026-11-29. **The coordinator builds the merge proof from GitHub, and the guard counts only CI result runs that GitHub Actions made in the CI workflow** |

## What it is

SF-GUARD-1 built the guard: it reads a merge proof
(`schemas/merge-proof.schema.json`) and answers allow or refuse. Nothing writes
that proof yet. The coordinator needs a reader in
`src/SoftwareFactory/Private/external/` (hard rule 2) and a pure builder that
turns what it read into the document:

- every check run named `CI result` on the head commit, and on the head of
  main, with every page read (a commit can have two: one from a push, one
  from a pull request);
- the review verdict of the current round, the security pass and the layer-2
  scan record, each with the commit it is for;
- every changed file of the pull request, every page, as `{path,
  previousPath}`: for a renamed file the old path too, from the rename field
  of GitHub's list of pull request files. That field is not verified from
  documentation here: a sandbox pull request that renames a file proves it.
  An empty list is Not known to the guard, so a failed read cannot look like
  "no file changed";
- the target's settings file as its JSON document (`settings`), as the target
  holds it. The guard reads it with `Read-SfTargetSettings`: the risky paths
  through `Test-SfRiskyPath`, and the trusted sources. The writer never makes
  its own list of risky paths or trusted sources;
- for each record, its source as GitHub gives it: the kind, the comment's
  login and its `performed_via_github_app` (or null);
- the merge base of the head and main;
- the labels of the job ticket;
- where the pause and the release stop live, and how they are read (neither
  has a home yet: decide it here, and change `docs/design.md` first);
- the item's version line and the version being worked on (SF-VERSIONS-1).

A read that fails writes null, never a guess (hard rule 13). A list that
stops after one page is not a complete read.

## What it must prove

- Each `CI result` run in the proof carries the GitHub App that made it (the check
  run's app), and the writer counts only runs made by GitHub Actions for the
  target's own CI workflow on main, so a branch that edits its workflow cannot
  make a `CI result` that always passes (security pass note on SF-GUARD-1).

- The proof carries whether the target's `CI result` job needs every other
  job of its workflow on the head commit, and the guard refuses when it does
  not (SF-CI-RESULT-NEEDS-1).

- A pull request that edits `.factory/settings.json` (for example, removes a risky
  path or adds a trusted source) is judged by the settings on main at
  `mainHeadCommit`, never by its own branch (test, and a sandbox run).

- Pester tests with the boundary mocked: each field null when its read fails,
  `found: false` when the read worked and found nothing.
- A list of more than one page is read in full, and a test fails when the
  second page is dropped.
- Every document the builder writes passes `merge-proof.schema.json`, and the
  guard reads it.
- In the sandbox: a pull request with two `CI result` runs on its head gives
  both runs in the proof.
- In the sandbox: a pull request that renames a file out of a risky path gives
  the old path in `previousPath`, and the guard asks for the security pass.
## Done (2026-11-29)

**What changed.**

- `docs/design.md` section 5 (Merging) says how the coordinator builds the
  merge proof, which `CI result` runs the guard counts, and the first form of
  a record comment on the job ticket.
- `schemas/merge-proof.schema.json` v1 -> v2 (`docs/schema-changes.md`).
  Each CI result run now says its GitHub App (`app`, the check run's app
  slug) and its workflow file (`workflowPath`). The new fields are
  `ciWorkflowPath` and `ciResultJob`.
- `src/SoftwareFactory/Private/external/MergeProofGitHub.ps1` holds the
  boundary reads. Each one is a GET through `Invoke-SfGitHubRest`, and every
  list is read to its last page. A check run or workflow run list whose item
  count is not GitHub's `total_count` is a failed read. A file that GitHub
  answers HTTP 404 for is found false. `Get-SfMergeProofJson` gives the proof
  as JSON for `Test-SfMergeAllowed`.
- `src/SoftwareFactory/Private/mergeproof/New-SfMergeProof.ps1` is the pure
  writer. Any read that fails gives null for each field that needs it. The
  settings come from main at `mainHeadCommit`. The changed files are null
  when their count is not the pull request's `changed_files`, because GitHub
  lists at most 3000 files. A pull request to another branch gets null for
  every proof about main.
- The guard counts a CI result run only when GitHub Actions made it
  (`github-actions`) in the CI workflow. The CI workflow is the one workflow
  file on main that has a `CI result` job. The guard reads only proof v2.
- The item said that the writer counts the runs. The guard counts them
  instead, because hard rule 12 puts every merge rule in the guard. The writer
  records every run with its GitHub App and its workflow file.
- `Test-SfTrustedCommentAuthor` (settings folder) is now the one rule for a
  trusted comment. The app's `Test-SfAppCoordinatorAuthor` calls it, and the
  record reader calls it too.
- `Get-SfCiResultJobState` also gives `Missing` and `HasAlways`. The bootstrap
  and the proof now use one rule for the `CI result` job.
- SF-CI-RESULT-NEEDS-1 is folded in and closed. Its fix lives entirely in
  this proof and its schema change, so a separate pull request would need a
  second change of the merge-proof schema.

**Tests.**

- `tests/unit/MergeProof.Tests.ps1` has 68 tests. They read GitHub answers
  recorded with `gh api` from factory-sandbox pull request 16 and main
  (`tests/fixtures/merge-proof/sandbox-pr16.json`, with the owner's handle
  replaced).
- The recorded answers give both CI result runs on the head (push and pull
  request), each with its GitHub App and its workflow file.
- When any one of 14 reads fails, exactly the fields that need it are null.
- A list split over two pages is read whole: changed files, check runs,
  workflow runs and comments. A dropped second page gives null.
- A pull request that edits `.factory/settings.json` is judged by main's
  settings.
- Further cases: a rename gives `previousPath`; a run from another GitHub
  App, and a workflow the branch added, are both recorded and not counted;
  the CI workflow and the `CI result` job are read; 12 record cases (trusted,
  untrusted, old commit, disagreement, malformed).
- The guard reads every proof the writer makes.
- `tests/unit/Guard.Tests.ps1` has new refusal, allow, Not known and
  never-throws cases. The samples and `guard-decision.refuse.json` are
  updated.

**Mutation checks.** 41 applied, 41 caught:

- 14 on the guard: the GitHub App filter, the workflow filter, the unknown CI
  workflow on the head and on main, the CI result job check, found false,
  jobs not needed, `if: always()`, the job id check, a run that does not say
  its fields, the shape of the jobs not needed, version 1, a found that is
  not true or false, and a job that is not an object.
- 27 on the writer and the reads: the settings ref, the partial list, the
  file count, the old path, the GitHub App slug, two runs for one check
  suite, the workflow path, the name filter, two CI workflows, a workflow
  file that cannot be read, two CI result jobs, the head ref of the job, the
  duplicate settings name, the default branch, the trusted author, two record
  lines, the verdict line, verdicts that disagree, head preferred, the newest
  record, the record kind, failed labels, refused settings, 404 as found
  false, `Missing`, the GitHub App of a comment, and a missing read of the
  head file.
- The last one (M27) survived its first run. A test was added, and then it
  was caught.

**Found on the way, filed.**

- SF-MERGE-PROOF-2: the pause, the release stop, the version and the layer-2
  answer have no home yet. The writer gives null for each, and the guard
  refuses as Not known.
- SF-MERGE-PROOF-SANDBOX-1: three cases still need a real sandbox pull
  request: a rename, a settings edit and a CI job that `CI result` does not
  need.
- SF-RECORD-WRITE-1: no reviewer writes the record line yet, and the security
  reviewer's template says SHIP where the guard needs CLEAN.
- SF-CI-RESULT-STEP-1: a branch can change the script of the `CI result`
  step.

**Independent review (FIX FIRST), and what was done.**

1. A record comment can be edited after it was written, and keeps its id,
   login and GitHub App. So an old FIX FIRST could be edited to SHIP. Fixed:
   a trusted record comment whose `updated_at` is not its `created_at`, or
   that has no change time, now gives a null record (Not known). Two tests
   cover it. The edit case is added to the What it must prove of
   SF-VERDICT-SOURCE-1.
2. A workflow step can make a check run named `CI result` through the Checks
   API with the workflow's own token, and its app is then `github-actions`.
   Fixed: `ciResult` and `mainCiResult` now hold `workflowRuns`, which is
   every workflow run of the commit with its file and its result. The guard
   refuses unless at least one run of the CI workflow is on the commit and
   every run of it completed with success. Guard tests and writer tests cover
   it. SF-CI-CHECKRUN-PROBE-1 is filed to measure whether such a check run
   joins the workflow run's check suite.
3. Notes:
   - The two GitHub App ids are gone from the fixture.
   - The help of `Get-SfMergeProofJson` and the design now say that the
     caller binds the pull request to the job ticket (SF-COORDINATOR-1).
   - The 3000-file limit and "top-level workflow files only" are now marked
     not verified.
   - The workflow reader's comment says that a multi-line flow `needs:`
     reads as jobs that are missing, which is safe.

Mutation checks of the fix round: 11 applied, 10 caught, 1 equivalent.

- Caught: no run of the CI workflow; a failed run; an unfinished run; runs of
  any workflow; runs of any commit; workflow runs that are missing; a
  workflow run with no file; an edited record; the writer drops the workflow
  runs; a workflow run with a bad commit.
- Equivalent: R9 removes the null and type checks of the change time. The
  `created_at -ne updated_at` compare still gives null when `updated_at` is
  missing, and R8 mutates that compare and is caught.
