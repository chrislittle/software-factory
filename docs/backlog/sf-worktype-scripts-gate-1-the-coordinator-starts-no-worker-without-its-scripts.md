# SF-WORKTYPE-SCRIPTS-GATE-1: the coordinator starts no worker for a work type whose scripts are missing

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code.

> **Open board** | Stage 1: pieces | 52 | **SF-WORKTYPE-SCRIPTS-GATE-1** | **The coordinator writes a start record for a work type that has no start script, and that worker never starts** |

## What it is

SF-WORKTYPE-SCRIPTS-1 built the check (`Get-SfWorkTypeScriptProblem`) and
put it in `Test-SfFactoryReady` and in the bootstrap's Your actions. The
owner runs the readiness check; the coordinator does not. So a coordinator
run still writes a start record for a work type with no script
(`Invoke-SfCoordinatorAction`, `start-worker`). The job then shows "The
builder runs" with no end.

The coordinator has no read of the file list of the default branch.
`Read-SfCoordinatorTargetFile` reads one file and throws on HTTP 404.

## What it must prove

- Before the start record, the coordinator checks the three scripts of the
  entry it starts. A missing script makes the job wait for the owner, and
  the reason names the work type and the path.
- A read that GitHub does not answer is a failed read (design section
  14.1), never "the script is missing".
- A path that is not a `.ps1` file under `.factory/` starts nothing.
- A kill-resume test: the run stops after the label write, the next run
  checks again, and no start record is written while a script is missing.
- The count of GitHub reads that the check adds to one worker start.
- A mutation check for each rule.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).
