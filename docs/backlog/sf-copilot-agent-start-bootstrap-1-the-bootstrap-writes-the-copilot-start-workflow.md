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

Tests: `tests/unit/CopilotStartBootstrap.Tests.ps1`. The build session
counted 22 tests (29 cases) in a stand-in for Pester. The review round below
corrects this: 25 tests, and Pester 5.9.1 runs 35 cases.

Mutation checks: the build session counted 18 applied and 18 caught, in the
stand-in. That claim was wrong for M10: under Pester its test failed on
every run (see the review round). The review round ran all of them again
under Pester 5.9.1, with the new ones.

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

Review round 1 (independent review: FIX FIRST, 3 to fix, 2 notes). Each
fix ran under the real runner, `./tools/Invoke-SfTests.ps1`, with Pester
5.9.1:

- MUST FIX 1, the test of a read that throws failed on every run. Its
  ParameterFilter read `$PSBoundParameters`, which is empty there. Fixed:
  the mock records each call with `$PesterBoundParameters`. The test now
  proves that the first plan gets no `-CopilotStart` and the second gets it
  as `$null`. The product code did not change.
- MUST FIX 2, with the Copilot cloud agent on, the GitHub Actions
  coordinator off, the environment ready and the factory source not
  readable, Your actions named the coordinator that is off, and said Not
  known twice. Fixed: `Get-SfModuleCopyPlan -For actions|copilot` names
  only the parts that run the copy: the GitHub Actions coordinator, the
  Copilot start workflow, or both, with a verb that agrees. The same holds
  for the stop sentence and the changed-copy sentence. The Copilot-only
  line now reads "Module copy: Not known. ... The Copilot start workflow
  needs the module copy ... Correct the factory clone, then run the
  bootstrap again." Tests compare each whole sentence, for each
  combination (6 cases), and check that the readiness line stays Passed.
- MUST FIX 3, no test held "scripts only at the catalogue paths". Fixed: a
  test gives the target a registry that names another valid start path.
  The bootstrap writes neither that path nor the catalogue path for start,
  and still writes status and stop.
- NOTE, `Test-SfCopilotAgentOn` reads "on", not `Test-SfWorkTypeUsable`.
  Kept, with a comment and a paragraph in design section 7. The catalogue
  entry is on and to-prove, and the owner proves it with a real start, so
  the files must come first. The workflow starts a worker only for a start
  record of a coordinator source, and the coordinator writes one only for
  a usable entry. The readiness line and the bootstrap still use the one
  function.
- NOTE, docs/architecture.md gives the test count of the file: 25 tests,
  35 cases under Pester. The other stale counts in that line were there
  before this branch (SF-ARCHITECTURE-DRIFT-1).

Mutation checks under Pester 5.9.1: 29 applied, 29 caught. The number is
the tests that failed, of 35.

- M1 the gate removed from the workflow plan: 10. M2 the gate lets
  not-known through: 6. M3 the workflow not added: 3. M4 the scripts not
  added: 4. M5 no module copy for the Copilot start: 4. M6 a copy the plan
  cannot make still writes the workflow: 1. M7 no readiness words: 7. M8
  no token step: 2. M9 `Invoke-SfBootstrap` never reads the environment:
  1. M10a a read that throws gives answers: 1. M10b the second plan gets
  no `-CopilotStart`: 2. M11 the plan never asks for the read: 2. M12 the
  boundary reads no script text: 1. M13 a script the target has is written
  over: 3. M14 a workflow the target has is written over: 2. M15
  `Test-SfCopilotAgentOn` ignores `on`: 3. M16 the script line ignores the
  planned scripts: 1. M17 a workflow with another text is not named: 1.
  M18 a script with another text is not named: 1.
- New: M19 the catalogue path rule removed: 1. M20 the stop sentence always
  names the GitHub Actions coordinator: 2. M21 the changed-copy sentence
  always names it: 2. M22 the plan never gives `-For copilot` with the
  coordinator on: 2. M23 it always gives it: 2. M24 the Copilot-only line
  starts "Not known:": 1. M25 no step for the owner: 1. M26 "needs" for
  two parts: 1. M27 "runs" for two parts: 1. M28 the Copilot-only copy
  plan names the coordinator: 2.

Documents: changed docs/design.md (section 7, the module copy line and the
"on" rule), docs/user-guide.md (the workflow needs the module copy),
docs/architecture.md (the test count) and this file. Checked, no change:
docs/agent-guide.md, docs/owner-actions.md, docs/schema-changes.md (no
schema changed), README.md.
