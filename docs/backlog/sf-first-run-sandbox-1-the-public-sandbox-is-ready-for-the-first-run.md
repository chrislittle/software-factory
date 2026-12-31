# SF-FIRST-RUN-SANDBOX-1: the public sandbox holds the practice project and the factory install that the first end-to-end run needs

**OPEN.** Filed 2026-12-16 by SF-FIRST-RUN-LIST-1. Kind: sandbox setup. It needs the owner's hands.

> **Open board** | Stage 1: pieces | 17 | **SF-FIRST-RUN-SANDBOX-1** | **The public sandbox has no practice project, no factory install and none of the GitHub Apps and secrets of the first run** |

## What is wrong

The first end-to-end run of SF-FLOWS-1 uses the GitHub Actions coordinator
in `factory-sandbox-public` (design section 14.5, decided 2026-12-16). That
repository is public since 2026-12-15, and it holds a one-line README only
(SF-ACTION-BUILDER-SANDBOX-1, Results so far).

The run needs `factory-sandbox-public` because:

- GitHub-hosted runners are free in a public repository (design section
  14.5, Cost).
- On GitHub Free, environment secrets work only in a public repository
  (design section 14.5). The decider workflow keeps the key of the decider
  GitHub App in an environment secret (design section 5, The decider's
  identity).

SF-SANDBOX-1 describes `factory-sandbox-public` only as the second
repository of the release flow. No item makes it ready for the first run.

## What to do

The build session does each step that needs no account action. The owner
does each step that needs his account, from the steps that the build
session gives him in the conversation.

1. A small practice project with a CI workflow whose last job is
   `CI result`, as `factory-sandbox` has (SF-SANDBOX-1).
2. One open item file in the factory's item format, on no risky path. A
   second open item would let one job stop the run of the other
   (SF-RUN-JOB-ISOLATION-1).
3. The install of the factory, with the one set of work types of
   SF-FIRST-RUN-LIST-1 only. The owner accepts each work type of the set
   that is not proven yet (`ownerAcceptsUnproven`). The owner merges the
   bootstrap pull request.
4. The owner installs the decider GitHub App on the repository, and does
   part 2 of action 16 of `docs/owner-actions.md` there.
5. The owner does part 3 of action 16 of `docs/owner-actions.md`: the
   Claude credential goes in the environment `factory-decider`
   (`CLAUDE_CODE_OAUTH_TOKEN` or `ANTHROPIC_API_KEY`), and the owner accepts
   the work type `decider-workflow`.
6. The owner gives the Claude GitHub App access to the repository.
7. One cloud scheduled task for the Claude cloud builder, and one for each
   Claude cloud reviewer, as `src/routines/README.md` says. The owner says
   yes first, because each run uses his Claude plan. Use the prompt text of
   that day: the last reviewer's session opens the job's pull request with the
   command that its prompt names (SF-CI-AFTER-REVIEW-1). The prompts of the reviewers are
   `src/routines/cloud-reviewer.prompt.md` and
   `src/routines/cloud-security-reviewer.prompt.md` (SF-CLOUD-REVIEWERS-1).
   That item lists what the first run of each reviewer must show.
8. The settings file turns the gaming check on, as the owner decided on
   2026-12-03 (design section 14.10). The test record check is on or off,
   as the owner decides (SF-FIRST-RUN-LIST-1, ranks 18 to 20).

## What it must prove

- `Test-SfFactoryReady` on `factory-sandbox-public` shows no Missing line
  for the parts of the first run, and the result is written here.
- The CI of the practice project passes on `main`, and `CI result` fails in
  one run where a test fails on purpose.
- The registry of the install holds the one set of work types of
  SF-FIRST-RUN-LIST-1, and no other work type is on.
- No real identifier is in the repository (CLAUDE.md hard rule 11).

## Results so far (2026-12-30)

- Steps 1 and 2: done. The practice project is a link checker, with one open
  item, LC-MISSING-FILE-1.
- Step 3: the install made 20 labels, the control issue and the bootstrap
  pull request. The pull request is not merged yet.
- Step 4 and the credential of step 5: the owner did them before the merge.
  So the decider is there when the first job comes. The names of the two
  secrets, the variable, the branch rule and the admin rule were read back
  through GitHub. Nobody read a value of a secret.
- Step 5, the work type `decider-workflow`, and step 8, the gaming check: they
  are in the bootstrap pull request, so the owner merges one time.
- Step 6: done before. A cloud scheduled task started on a label of this
  repository on 2026-12-28.
- Step 7: the three cloud scheduled tasks are made, after the owner's yes. The
  text of each one was read back and is the same as the reviewed prompt. Each
  one starts only on its start label, and has no connector. The model is
  Claude Opus 5.5, as the registry says. No task has run yet.
- Step 8, the test record check: the owner decided on 2026-12-30 that it is
  off for the first job. The second flow of SF-FLOWS-1 turns it on.
- The comment limit waits until the first job is done. Nobody knows if a
  GitHub App can comment under the limit, and a refused answer of the decider
  would stop the first job. Until then, the coordinator workflow starts no
  run for a comment of a stranger.
- The control issue has the label `factory:paused` before the merge. So the
  merge can make a job ticket, and it starts no decider and no worker.
- Step 9: the owner merged the bootstrap pull request (merge commit
  f975263c). CI on main passed. The first coordinator run after a finished CI
  run passed too, and it made job ticket 11 for LC-MISSING-FILE-1.
- GitHub blocked the coordinator run of the pull request event, because the
  repository is public (SF-ACTIONS-HOST-PRT-POLICY-1). The factory stays
  paused until the sandbox has the new workflow file, so the first job shows
  no blocked run.
- The readiness check after the merge: each line that the first job needs is
  Passed. Missing are Branch protection, Merge identity, Merge environment,
  Reviewer identity, Comment limit and Worker admin rights. No PC worker is
  on.
- The first job, 2026-12-30: LC-MISSING-FILE-1, job ticket 11, pull request 13.
  The pause ended at 20:55:29 UTC. The decider answered at 20:58:20. The builder
  ended round 1 at 21:02:30. The review of round 1 said FIX FIRST at 21:05:02,
  for a network call on Windows. The builder ended round 2 at 21:09:38. The
  review said SHIP at 21:12:19, and the guard then allowed the merge at commit
  73e8a08f. The owner ran the merge command, and GitHub merged at 21:17:47
  (merge commit 83909a35). CI on main passed.
- Found in that job: the end of the pause woke no job (SF-PAUSE-WAKE-1); extra
  cloud sessions started (SF-CLOUD-WORKER-NOISE-1); the CI ran in each round
  (SF-CI-AFTER-REVIEW-1); the job ticket did not show that it waited for the
  merge (SF-READY-TO-MERGE-1). The merge command prints nothing while it reads
  the proofs, so it looks stopped (SF-MERGE-COMMAND-PROGRESS-1).
- Left: the CI run that fails on purpose, and the comment limit after the
  first job. Also left: after the next update of the module copy, set and
  remove the pause, and record the run that steps the open jobs with no other
  event (SF-PAUSE-WAKE-1).
- At the end of the tests, the owner revokes the Claude token of the decider
  (action 16 of `docs/owner-actions.md`).
