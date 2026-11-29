# SF-TOOLS-COPILOT-1: an owner with only GitHub Copilot cannot finish the install

**DONE 2026-11-29.** PR: feat/sf-actions-bootstrap-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-TOOLS-COPILOT-1** | 2026-11-29. **With -Tools copilot the GitHub Actions workflow fills the coordinator, so the coordinator no longer stops a Copilot owner** |

## What is wrong

`Invoke-SfBootstrap -Tools copilot` stops and names the coordinator. The only
coordinator without Claude is the Azure Functions app, which is not built
(SF-FUNCTION-FALLBACK-1), and no owner can accept a not-built choice. Without
`-AcceptUnproven`, the plan also has no measured choice for a reviewer or the
release security scan: Copilot code review, the Copilot CLI reviewer and the
target's code scanning have no sandbox measurement yet
(SF-REVIEW-BAKEOFF-1). SF-ACTIONS-HOST-1 builds a coordinator in a GitHub
Actions workflow of the target (design section 14.5), which needs no Azure
and no Claude.

## What it must prove

- SF-ACTIONS-HOST-1's catalogue entry has `needs` that the copilot choice
  covers, and `measuredBy` after its sandbox probes.
- A Copilot reviewer and a release security scan are measured in the sandbox.
- Then `-Tools copilot` gives a plan that does not stop (the test in
  `tests/unit/InstallNovice.Tests.ps1` that says it stops changes to say so).

## Done (2026-11-29)

Built together with SF-ACTIONS-BOOTSTRAP-1, which holds the details, the
mutation checks and the sandbox run.

- The GitHub Actions coordinator's catalogue entry needs `none`, which the
  copilot choice covers, and has `measuredBy` `SF-ACTIONS-HOST-1` (probes 1,
  2, 3 and 5 measured it in `factory-sandbox`). So `-Tools copilot` accepts
  it, and the bootstrap writes its workflow and module copy.
- `-Tools copilot` no longer stops on the coordinator. The test in
  `tests/unit/InstallNovice.Tests.ps1` changed to say so: the plan stops on
  the reviewer and the release security scan only.
- Not done here: no Copilot reviewer and no release security scan is
  measured in the sandbox, so a Copilot owner names one of each with
  `-AcceptUnproven`. The sandbox run on `factory-sandbox-new` used
  `-AcceptUnproven copilot-code-review, code-scanning-release-scan` and
  finished the install: Test-SfFactoryReady passed the coordinator check.
  Filed as SF-TOOLS-COPILOT-2, with the reviewer's trusted source.