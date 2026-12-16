# SF-WINDOWS-BUILDER-RUNNER-1: a builder on GitHub cannot run the tests of a target that needs Windows

**OPEN.** Filed 2026-12-16 by SF-OUTSIDE-FINDINGS-1, from issue 126 of this repository. Kind: design, probe in the sandbox, and code.

> **Open board** | Stage 1: pieces | 66 | **SF-WINDOWS-BUILDER-RUNNER-1** | **A builder on GitHub runs only on Linux, so it cannot run the tests of a target that needs Windows** |

## What is missing

The builder-only pool of single-use runners is Ubuntu x64
(SF-COPILOT-RUNNER-PROBE-1, SF-BUILDER-RUNNER-STARTER-1, design section 7,
Where builders run by default). Some targets need Windows to run their
tests: for example PowerShell 7 on Windows with pinned test tools, and
Windows PowerShell 5.1 for scripts that run inside a Windows guest.

A builder on such a target cannot run the target's tests. It writes the
change with no test run, and learns the result only from the target's CI:
one full CI run for each try. It also cannot run the mutation checks that
the target's rules ask for before the pull request.

## The owner's decision (2026-12-16)

The owner said that the factory must support this kind of target. A
Windows target is the reason the factory is built. So this item is in
Stage 1, not in the list of things not wanted yet. The order of targets
does not change: the first real target is small, and the larger Windows
target comes when the factory is solid (SF-FIRST-TARGET-ORDER-1). This item
must be done before that larger target.

## What is known

GitHub's page says that the Copilot cloud agent "is only compatible with
Ubuntu x64 and Windows 64-bit runners"
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/coding-agent/customize-the-agent-environment,
read 2026-12-14 by SF-COPILOT-RUNNER-PROBE-1). So a Windows builder-only
runner is possible on the page. It is not measured.

Not verified: whether a Claude builder (a cloud scheduled task, or the
Claude Code GitHub Action) can run on a Windows runner, and what a single-use
Windows runner costs and how long it takes to start.

## What it must prove

- The design first: section 7 names a Windows builder-only pool beside the
  Ubuntu pool, and the work type or the settings file says which pool a
  target's builder uses.
- In the sandbox: a Copilot cloud agent job on one single-use Windows x64
  builder-only runner. The runner is never a CI runner (the owner's rule of
  2026-12-14). The job runs one Pester test file under PowerShell 7 and one
  under Windows PowerShell 5.1, and the agent reports both results.
- After the job: the runner removed itself, the machine is deleted, and a
  check before the delete records no sign-in and no key of the owner on it.
- Record the time to start the machine and the cost of the run.
- The same for a Claude builder, or a record that it cannot run there.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 3 (blocks the main goal): a Windows target has no builder off the PC. `src/routines/cloud-worker.prompt.md` steps 3 and 9 install Linux PowerShell and the factory's own test tools for every target; the runner pool is Ubuntu (design line 3772); routing knows only `pc-tools` and `local-suite` (`JobRouting.ps1:236-246`); the PC worker clone limit is 180 seconds and the path limit is 160 (`PcWorkerStart.ps1:50,141-146`); the factory's CI runs on Linux only.
