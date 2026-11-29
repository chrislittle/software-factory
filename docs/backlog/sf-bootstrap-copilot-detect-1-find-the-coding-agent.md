# SF-BOOTSTRAP-COPILOT-DETECT-1: the bootstrap finds the Copilot coding agent where GitHub lists it

**OPEN.** Filed 2026-11-29 by SF-BOOTSTRAP-1. Kind: code.

> **Open board** | Open work | 40 | **SF-BOOTSTRAP-COPILOT-DETECT-1** | **The bootstrap cannot see the Copilot coding agent, so it switches it off** |

## What is wrong

The bootstrap reads the REST list of assignees to see whether the Copilot
coding agent is on a target. On `factory-sandbox` (2026-11-29) that list held
only the owner, while GitHub's suggested actors list (GraphQL
`suggestedActors(capabilities: CAN_BE_ASSIGNED)`) held `copilot-swe-agent`,
and assigning `copilot-swe-agent[bot]` through REST started the agent. So the
bootstrap set the agent off on a repository where it works.

## What it must prove

- The tool check reads the suggested actors list from the PC (GraphQL works
  from the PC; it is refused only inside routines), or tries a reversible
  check that is measured to be safe; a test with each answer shape.
- On `factory-sandbox` the plan sets the Copilot coding agent on.