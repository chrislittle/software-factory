# SF-DECIDER-PRIVATE-POOL-1: a private target gets no decider workflow

**OPEN.** Filed 2026-12-28 by SF-DECIDER-WORKFLOW-1. Kind: code and probe.

> **Open board** | Stage 1: pieces | 71 | **SF-DECIDER-PRIVATE-POOL-1** | **A private target gets no decider workflow, because no setting names the owner's builder-only pool of runners** |

## What is wrong

Design section 5, Where the decider workflow runs: on a private target, the
decider workflow runs on the owner's builder-only pool of single-use
self-hosted runners, never on GitHub-hosted minutes. No setting names that
pool (SF-SETTINGS-BUILDER-RUNNER-1 is open). So the bootstrap writes no
decider workflow for a private target, or for one whose visibility is Not
known (`Get-SfDeciderWorkflowPlan`), and Your actions says why. Each new job
of such a target waits for the owner.

## What it must prove

- After SF-SETTINGS-BUILDER-RUNNER-1: the bootstrap writes the workflow for a
  private target with the pool of the settings file in `runs-on` of both
  jobs, and never `ubuntu-latest`. A Pester test and a mutation check.
- With no pool in the settings file, the bootstrap still writes nothing and
  says why.
- The template needs PowerShell 7 and git on the runner. The design says what
  the pool's machine must hold.
- In a private sandbox: the two jobs start on the pool, each on a fresh
  machine, and the job `post` gets the environment's secret there. The date,
  the run numbers and the spend are written here.
