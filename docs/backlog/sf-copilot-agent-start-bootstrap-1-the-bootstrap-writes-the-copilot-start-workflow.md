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

- When the Copilot cloud agent is on in the registry, the bootstrap's pull
  request holds `.github/workflows/factory-copilot-start.yml` and the module
  copy in `.factory/module/`, as for the GitHub Actions coordinator
  (SF-ACTIONS-BOOTSTRAP-1). The scripts of the work type go with them, if
  SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 has not added them.
- Your actions holds the steps for the token: the target repository only,
  the permissions of design section 7, an expiry date, and the secret.
  Every sentence follows the owner-words skill.
- `Test-SfFactoryReady` shows whether the secret exists, by its name, or
  Not known. It never reads the value.
- Tests for each, and a mutation check for each rule.
