# SF-COPILOT-AGENT-START-BOOTSTRAP-1: the bootstrap writes the Copilot start workflow and asks for the token

**OPEN.** Filed 2026-12-15 by SF-COPILOT-AGENT-START-NO-PC-1. Kind: code. After SF-COPILOT-AGENT-START-TOKEN-PROBE-1.

> **Open board** | Stage 1: pieces | 28 | **SF-COPILOT-AGENT-START-BOOTSTRAP-1** | **The bootstrap does not write the Copilot start workflow or its scripts, and Your actions does not ask for the token** |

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
