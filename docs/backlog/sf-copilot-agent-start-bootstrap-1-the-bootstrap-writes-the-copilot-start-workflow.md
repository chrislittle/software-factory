# SF-COPILOT-AGENT-START-BOOTSTRAP-1: the bootstrap writes the Copilot start workflow and asks for the token

**DONE 2026-12-16.** PR: feat/sf-copilot-agent-start-bootstrap-1-bootstrap-writes-start.

Filed 2026-12-15 by SF-COPILOT-AGENT-START-NO-PC-1. Kind: code. After SF-COPILOT-AGENT-START-TOKEN-PROBE-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-COPILOT-AGENT-START-BOOTSTRAP-1** | 2026-12-16. **The bootstrap writes the Copilot start workflow, its scripts and the module copy only when the environment is ready, and Your actions gives the token steps** |

## What is wrong

SF-COPILOT-AGENT-START-NO-PC-1 built the workflow template
`factory-copilot-start.yml` (with `Get-SfCopilotStartWorkflowText`) and the
three scripts of `copilot-coding-agent`. The bootstrap writes none of them
into a target. Your actions does not tell the owner to make the token and the
secret `FACTORY_COPILOT_START_TOKEN`.

## What it must prove

- When the Copilot cloud agent is on in the registry, and
  `Test-SfCopilotStartWorkflowAllowed` says yes for the decision of
  `Get-SfCopilotStartEnvironmentDecision`, the bootstrap's pull request
  holds `.github/workflows/factory-copilot-start.yml` and the module copy
  in `.factory/module/`, as for the GitHub Actions coordinator
  (SF-ACTIONS-BOOTSTRAP-1). The scripts of the work type go with them, if
  SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 has not added them.
- When the decision is missing or not-known (no environment, a branch rule
  that allows more than the default branch, a repository secret of the
  same name, a private target on GitHub Free, a read that failed), the
  bootstrap does not write the workflow, and its report says why, with the
  words of the readiness line Copilot start. A test proves that it refuses.
- Your actions holds the steps for the token and the environment
  (docs/owner-actions.md, action 17): the target repository only, the
  permissions of design section 7, an expiry date, and the secret of the
  environment `factory-copilot-start`, never a repository secret. Every
  sentence follows the owner-words skill.
- `Test-SfFactoryReady` already shows the line Copilot start, by the names
  of the environment and the secret, or Not known. It never reads the
  value (security pass of SF-COPILOT-AGENT-START-NO-PC-1).
- Tests for each, and a mutation check for each rule.

## Done (2026-12-16)

What was built:

- `Test-SfCopilotAgentOn`: one rule for "the Copilot cloud agent is on".
  The readiness line Copilot start, `Test-SfFactoryReady` and the bootstrap
  use it.
- `Get-SfCopilotStartWorkflowPlan` holds the gate
  (`Test-SfCopilotStartWorkflowAllowed` on the decision of
  `Get-SfCopilotStartEnvironmentDecision`): refused, add, same or differs.
  No other code takes the workflow text.
- `Get-SfCopilotAgentScriptPlan`: the start, status and stop scripts of the
  Copilot cloud agent, from the templates, only at the paths the catalogue
  names. A script the target has is never changed; another text gets a line
  in Your actions.
- `New-SfBootstrapPlan -CopilotStart`: when the agent is on, the plan sets
  `NeedsCopilotStart` and `NeedsFactorySource`. With the decision ready, the
  pull request holds the workflow, the three scripts and the module copy,
  also with the GitHub Actions coordinator off. Else it holds none of them,
  and Your actions gives the words of the readiness line Copilot start and
  the token step (`Get-SfCopilotStartTokenAction`). A module copy that the
  plan cannot make writes no Copilot start file, and does not stop the
  bootstrap. The script line of Your actions counts the scripts of the pull
  request.
- `Invoke-SfBootstrap` reads the environment through the boundary
  (`Get-SfCopilotStartEnvironmentState`) only when the plan needs it. A read
  that throws is `$null`: Not known, and no workflow.
- `Read-SfBootstrapTarget` reads the text of each `.ps1` file under
  `.factory/work-types/`, so a second run compares the scripts.
- docs/owner-actions.md, action 17, has the steps to make the token: the
  target repository only, the permissions of design section 7, an expiry
  date, and the environment secret, never a repository secret.

Tests: `tests/unit/CopilotStartBootstrap.Tests.ps1`, 22 tests (29 cases).

Mutation checks: 18 applied, 18 caught.

- M1 the gate removed from the workflow plan: caught (8 tests).
- M2 the gate lets not-known through: caught (4).
- M3 the workflow not added to the files: caught (2).
- M4 the scripts not added to the files: caught (3).
- M5 no module copy for the Copilot start: caught (3).
- M6 a copy the plan cannot make still writes the workflow: caught (1).
- M7 no readiness words in Your actions: caught (7).
- M8 no token step in Your actions: caught (2).
- M9 `Invoke-SfBootstrap` never reads the environment: caught (1).
- M10 a read that throws gives answers: caught (1).
- M11 the plan never asks for the read: caught (2).
- M12 the boundary reads no script text: caught (1).
- M13 a script the target has is written over: caught (3).
- M14 a workflow the target has is written over: caught (2).
- M15 `Test-SfCopilotAgentOn` ignores `on`: caught (3).
- M16 the script line ignores the planned scripts: caught (1).
- M17 a workflow with another text is not named: caught (1).
- M18 a script with another text is not named: caught (1).

Found on the way:

- Pester and PSScriptAnalyzer could not be installed in the build session:
  the network refused the PowerShell Gallery and nuget.org. The tests and
  the mutation checks ran in a small stand-in for Pester, outside the
  repository. Its results for the other bootstrap test files were the same
  on `main` and on this branch. CI runs the real Pester.
- GitHub's documentation site was not reachable from the build session. The
  click path of a fine-grained token in action 17 and in Your actions is not
  verified (SF-COPILOT-AGENT-START-TOKEN-STEPS-1).
- An open bootstrap pull request that was made before the environment was
  ready lacks the Copilot start files. A run after the environment is ready
  stops and says that the bootstrap did not make that pull request
  (SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1).
- SF-COPILOT-AGENT-START-TOKEN-PROBE-1 has not run. The workflow that the
  bootstrap writes is still not proven to start the agent. The gate keeps the
  token out of a repository secret in the meantime.
- Two bullets of design section 7 had run into the line before them. They
  are separate again.

Left out, each as a new item:

- SF-COPILOT-AGENT-START-TOKEN-STEPS-1: read GitHub's page for fine-grained
  tokens and correct the click path.
- SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1: a bootstrap pull request of
  an earlier run is reported as not the bootstrap's.
