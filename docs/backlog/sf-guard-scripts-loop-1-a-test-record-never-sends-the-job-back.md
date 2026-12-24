# SF-GUARD-SCRIPTS-LOOP-1: a test record that asks for changes never sends the job back to the builder

**OPEN.** Filed 2026-12-24 by SF-LABEL-REPAIR-PARTIAL-1. Kind: code.

> **Open board** | Open work | 146 | **SF-GUARD-SCRIPTS-LOOP-1** | **A test record that says NO TEST, PASSES ON BASE or FAILS ON HEAD does not send the job back: the run uses its 5 steps, and the job waits for the owner** |

## What is wrong

At CI, a test record on the head commit that says NO TEST, PASSES ON BASE or
FAILS ON HEAD must send the job back to the builder with the next round
(design section 5, The test record step). In a run of the coordinator this
does not happen. The run asks two questions for this step:

1. The step table asks for the guard. `Resolve-SfCoordinatorGuardStep` runs
   the step table again with the guard's decision.
2. The step table then asks for the scripts of the builder (`ask-scripts`).
   `Resolve-SfCoordinatorScriptStep` runs the step table again with the
   answers. It builds the job from `$Read.Job`, which has no guard decision.

So the step table asks for the guard again. The run does not do `ask-guard`
as an action, so no label moves. The step counts as one step, and the run
reads the job again. After 5 steps the run stops: "The coordinator stopped
after 5 steps in one run. The step table did not give a wait." The job waits
for the owner. No worker starts and no merge opens.

Measured on 2026-12-24 with the model of GitHub in
`tests/unit/Coordinator.Tests.ps1`: a job at CI, round 1, with a SHIP, a CI
result that passed and a NO TEST record on the head. The tests of the step
table alone pass, because they give it both answers at the same time.

## What it must prove

- A Pester test in `tests/unit/Coordinator.Tests.ps1`: one run on a job at CI
  with a NO TEST record on the head moves the job to Building with round 2 and
  starts one builder. The guard's decision and the script answers come from
  the coordinator's own code, with no mock of the two resolve functions. The
  same for PASSES ON BASE and FAILS ON HEAD, with `-Lock comments` and
  `-Lock none`.
- The run asks the guard one time for each read of the job.
- A guard decision for one read is never used for a later read.
- The mock of `Resolve-SfCoordinatorScriptStep` in the tests of
  SF-LABEL-REPAIR-PARTIAL-1 is gone, and those tests still pass.
- A mutation check of each new rule.
