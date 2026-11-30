# SF-MERGE-PROOF-SANDBOX-1: the merge proof is run on real sandbox pull requests that rename, edit the settings and add a CI job

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-1. Kind: probe.

> **Open board** | Stage 2: flows | 12 | **SF-MERGE-PROOF-SANDBOX-1** | **The merge proof is tested on recorded answers of one merged pull request; three cases still need a real sandbox pull request** |

## What it is

SF-MERGE-PROOF-1 tested the merge proof with GitHub answers recorded from
pull request 16 of `factory-sandbox` (two `CI result` runs on its head, push
and pull request, each in its own check suite). It changed those answers in
the tests for three cases that no real pull request has shown yet:

- a renamed file: the tests use GitHub's documented `previous_filename`
  field, which no sandbox answer has shown;
- a pull request that changes `.factory/settings.json`: the tests prove the
  writer reads main's settings, but no real run did;
- a pull request that adds a CI job and does not add it to the `needs` of
  `CI result` (SF-CI-RESULT-NEEDS-1).

Run `Get-SfMergeProofJson` and `Test-SfMergeAllowed` from a PC on one open
sandbox pull request for each case. Record the answers into
`tests/fixtures/merge-proof/` with the owner's GitHub handle replaced.

## What it must prove

- A pull request that renames a file out of a risky path gives the old path
  in `previousPath`, and the guard asks for the security pass.
- A pull request that removes a risky path from `.factory/settings.json` is
  judged by main's settings: the guard asks for the security pass.
- A pull request that adds a job to the CI workflow and not to `CI result`
  gives that job in `ciResultJob.missingNeeds`, and the guard refuses with a
  sentence that names it.
- Each recorded answer passes `tests/unit/NoLiveIdentifiers.Tests.ps1`.
- Two separate runs of the CI workflow on one commit, the older failed or cancelled (for example by a concurrency group): the guard refuses that commit for good, a safe false refusal. Measure whether GitHub's run list shows only the newest attempt of a re-run, and decide whether an older separate run should still count (re-check of SF-MERGE-PROOF-1).
- SF-MERGE-PROOF-2: an `unlabeled` issue event of the control issue, recorded
  into `tests/fixtures/merge-proof/`. The tests build it from the shape of a
  `labeled` event; the recording shows the fields are the same (`actor.login`,
  `label.name`, `created_at`, `id`).

Found again by SF-SECURITY-REVIEW-1 (SR-07), 2026-11-29: every fact about GitHub rests on two recorded files. The review asks for a read-only contract check that the owner runs against the sandbox before each release: it replays the merge proof reads and compares the shape of each answer with the fixtures (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
