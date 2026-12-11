# SF-CI-CHECKRUN-PROBE-1: measure whether a check run made through the Checks API joins the check suite of a workflow run

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-1 (review). Kind: probe.

> **Open board** | Stage 2: flows | 13 | **SF-CI-CHECKRUN-PROBE-1** | **Not measured: can a CI step make a CI result check run that looks like a run of the CI workflow** |

## What it is

The guard counts a `CI result` check run only when GitHub Actions made it
(app `github-actions`) in the CI workflow. It finds the workflow from the
check suite of the check run (SF-MERGE-PROOF-1). A step of any workflow can
call the Checks API with the workflow's own token and make a check run
named `CI result`. That check run then also has the app `github-actions`.
Whether it joins the check suite of the workflow run that made it, and so
gets the CI workflow's path, is not measured.

Since the SF-MERGE-PROOF-1 review, the guard also needs every workflow run of
the CI workflow on the commit to be completed with success. Then a forged
check run alone does not open the guard. The probe tells whether that rule
is the only thing that stops it, or one of two.

## What it must prove

- In `factory-sandbox`, on a branch: a workflow step makes a check run named
  `CI result` with conclusion success through the Checks API (permission
  `checks: write`). The recorded answers of the check runs and the workflow
  runs on that commit say which check suite it joined.
- The answers are recorded into `tests/fixtures/merge-proof/`, and a test
  shows the guard's answer on that real shape.
- `docs/design.md` section 5 states the measured fact, with its date.

## Added 2026-12-11 (SF-CI-RESULT-READ-1)

The factory now reads the `CI result` runs from the jobs of the workflow
runs (`actions/runs/<id>/jobs`), not from the check runs of the commit.
The question of this probe is now: does a check run that a step makes
through the Checks API show in the jobs list of a workflow run? Record the
jobs list of each run on that commit too.