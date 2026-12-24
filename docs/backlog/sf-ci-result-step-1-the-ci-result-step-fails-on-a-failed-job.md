# SF-CI-RESULT-STEP-1: the guard does not yet check that the CI result job fails when a job it needs fails

**DONE 2026-12-24.** PR: fix/sf-ci-result-step-1-changed-step-is-seen. Filed 2026-11-29 by SF-MERGE-PROOF-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-RESULT-STEP-1** | 2026-12-24. **The guard refuses a merge when the CI result job, or the workflow around it, is not the factory's own** |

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

## Done (2026-12-24)

**What changed.** The guard compares the `CI result` job at the head commit
with the factory's own job (design section 5, Merging). It refuses when the
check step, a key of the job or a key of the workflow is not on the list. The
other option, the security pass, adds nothing: the floor of risky paths holds
`.github/**` already (SF-RISKY-FLOOR-1), and that pass is a model's judgement.

- `Private/bootstrap/CiResultJob.ps1` is the one rule. The merge proof, the
  bootstrap and the readiness check read through it.
- The name, the `needs` and the `if` of the job come from the tree of the
  file. This closes SF-CI-RESULT-READ-TREE-1.
- The merge proof has version 7: `ciResultJob.differences`, and `found` can be
  null. The branch of SF-OWNER-LABEL-RULE-1 also takes a new proof version.
  The branch that merges later renumbers its own.
- The bootstrap and `Test-SfFactoryReady` name each difference and what the
  owner does. The agent guide has the whole job (The CI result job).

**What it costs.** A target with its own `CI result` script, or with `env` at
the top of its CI workflow, gets no merge until the owner changes it. The
owner can reverse the choice on `env`.

**Tests.** `tests/unit/CiResultJob.Tests.ps1` is new. It drives each workflow
text through the proof, the schema and the whole guard. On the code before
this item, 139 of its 166 first tests failed, most because the guard allowed
the attack. Cases were added to the tests of the guard, the attack list, the
bootstrap and the readiness check. The check script was also run by hand with
needed jobs named `Keys`, `Count`, and `Tests` beside `tests`: it failed each
time that one of them failed.

**Mutation checks.** 67 applied, 67 caught, one at a time, in copies of the branch.
Four survived the first runs. Three showed a missing test: text of the same
length with a hidden character at another place, a second variable after the
good one, and a second `jobs` key with the same job ids. One showed a
condition in the bootstrap that nothing needed, and it is removed.

**Left open.** The run in `factory-sandbox` is SF-CI-RESULT-STEP-SANDBOX-1.
A step that wakes the coordinator needs a change of the guard's list
(SF-BOOTSTRAP-CI-WAKE-1).
