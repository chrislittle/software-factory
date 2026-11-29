# SF-COORDINATOR-GUARD-1: the coordinator gives the guard its merge proof, and makes the merge call when the owner allows it

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code.

> **Open board** | Stage 1: pieces | 33 | **SF-COORDINATOR-GUARD-1** | **The coordinator asks the guard with no merge proof yet, so every job at CI waits for the owner** |

## What it is

Design section 5, Merging and Who makes the merge call. SF-COORDINATOR-1
built the run: when the step table asks the guard, the run calls
`Test-SfMergeAllowed`. It gives the guard no proof yet (the proof is null),
so the guard refuses as Not known and the job waits for the owner. Nothing
merges.

SF-MERGE-PROOF-1 builds the merge proof writer. This item joins it to the
run (`Get-SfCoordinatorGuardDecision` in
`src/SoftwareFactory/Private/coordinator/CoordinatorRun.ps1`), and builds
the merge call for the case where the settings file says the coordinator
routine makes it (`mergeCall: coordinator-routine`):

- the guard runs again on the pull request's head in the same run;
- the merge call carries the commit id the guard allowed, so GitHub refuses
  it when the head moved (measured, SF-ROUTINE-PROBES-1, probe 3);
- the merge call needs `PUT` on the merge path in `Invoke-SfGitHubRest`, for
  that one path shape only, with a test that every other `PUT` is refused.

Until the owner decides who makes the merge call (docs/owner-actions.md),
the run makes none: the step stops with "The coordinator could not make the
merge call. The step stopped."

## What it must prove

- A Pester test: the proof the run gives the guard is the writer's document
  for the head commit, and an allow for another commit merges nothing.
- A Pester test: with `mergeCall` other than `coordinator-routine`, a job the
  guard allows waits at CI and no merge call is made.
- A Pester test: the merge call carries the commit of the guard's allow.
- A mutation for each rule.
- In `factory-sandbox`, after the owner allows the call: one job merges at
  the guarded commit, and a push after the guard makes GitHub refuse it.
