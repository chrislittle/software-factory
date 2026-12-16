# SF-BUILDER-SETUP-FROM-CI-1: the install writes the builder setup from the target's CI files and proves it with one trial job

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1, from the results of SF-COPILOT-RUNNER-PROBE-1. Kind: design and code.

> **Open board** | Open work | 128 | **SF-BUILDER-SETUP-FROM-CI-1** | **A builder machine has none of the target's CI tools, so a builder cannot run the target's tests before it pushes** |

## What is wrong

On 2026-12-14 the Copilot cloud agent ran two jobs in `factory-sandbox` on
builder-only single-use runners (SF-COPILOT-RUNNER-PROBE-1, Results so
far):

- In run 1 the machine had only the runner and git. The agent could not
  run the sandbox's Pester tests, because the machine had no `pwsh`. It
  finished the job anyway, with no test run.
- In run 2 `copilot-setup-steps.yml` installed PowerShell, Pester and
  PSScriptAnalyzer at the CI versions. The agent ran the tests.

So a builder machine needs the tools that the target's CI uses. Nothing
in the install writes that setup today. The same is true for the setup
script of the Claude cloud environment in Anthropic's cloud
(SF-CLOUD-BUILDER-1).

## What it must prove

- The design first: section 7 (Where builders run by default) and the
  install section say what the install reads and what it writes.
- The install reads the target's CI files and writes, from them:
  - the builder setup (`copilot-setup-steps.yml` for the Copilot cloud
    agent);
  - the setup script of the Claude cloud environment.
- Each tool keeps the version that the CI file pins. A tool with no pinned
  version is named to the owner, never guessed.
- **One trial job before real jobs.** A self-hosted CI runner can have
  tools that are preinstalled and that no CI file names. The trial job on
  the builder host runs the target's tests, and it finds those tools. A
  tool that the trial job does not find makes the target wait for the
  owner, with a reason that names the tool.
- A trial job that could not run is Not known, never a pass.
- Pester tests and a mutation check for each rule, with CI files of more
  than one shape as test data (one that pins versions, one that does not,
  one that uses a self-hosted CI runner).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 3 (blocks the main goal): a Windows target has no builder off the PC. `src/routines/cloud-worker.prompt.md` steps 3 and 9 install Linux PowerShell and the factory's own test tools for every target; the runner pool is Ubuntu (design line 3772); routing knows only `pc-tools` and `local-suite` (`JobRouting.ps1:236-246`); the PC worker clone limit is 180 seconds and the path limit is 160 (`PcWorkerStart.ps1:50,141-146`); the factory's CI runs on Linux only.
