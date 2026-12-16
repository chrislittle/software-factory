# SF-CI-RESULT-STEP-1: the guard does not yet check that the CI result job fails when a job it needs fails

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-1. Kind: code.

> **Open board** | Stage 1: pieces | 26 | **SF-CI-RESULT-STEP-1** | **A branch can change the CI result job's script so it passes when a job fails, and the guard does not see it** |

## What it is

SF-MERGE-PROOF-1 and SF-CI-RESULT-NEEDS-1 made the guard read the `CI
result` job of the CI workflow at the head commit: it must need every other
job and run with `if: always()`. The guard does not read what the job's
steps do. A branch can change the step to `exit 0`, and `CI result` then
passes while a job it needs fails.

Today one thing stops it: the target's settings file can list `.github/**`
as a security pass path, and the security reviewer then reads the change.
That depends on the target's settings. Options to weigh:

- the merge proof gives whether the CI workflow file at the head is the same
  as on main, and the guard needs the security pass when it is not;
- the guard compares the `CI result` step with the bootstrap's script
  (`Templates/bootstrap/ci-result-step.txt`).

Change `docs/design.md` first.

## What it must prove

- A Pester test: a proof whose `CI result` job at the head has a step that
  does not fail on a failed job is refused, or needs the security pass,
  whatever the settings' risky paths say.
- A mutation for the new refusal (CLAUDE.md hard rule 12).
- In `factory-sandbox`: a pull request that changes the `CI result` step to
  pass always is refused by the guard.
