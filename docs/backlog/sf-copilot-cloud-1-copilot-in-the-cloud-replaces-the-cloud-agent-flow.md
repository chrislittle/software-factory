# SF-COPILOT-CLOUD-1: the factory knows whether "Copilot in the cloud" changes how an assigned issue starts the Copilot cloud agent

**OPEN.** Filed 2026-11-29 by SF-PRODUCT-NAMES-1. Kind: probe.

> **Open board** | Open work | 91 | **SF-COPILOT-CLOUD-1** | **GitHub has a new Copilot cloud experience, and its effect on the Copilot builder is not known** |

## What it is

SF-PRODUCT-NAMES-1 read GitHub's pages on 2026-11-29:

- The changelog of 2026-04-01 says "Copilot cloud agent (formerly known as
  Copilot coding agent)"
  (https://github.blog/changelog/2026-04-01-research-plan-and-code-with-copilot-cloud-agent/).
  The factory now says "Copilot cloud agent".
- The changelog of 2026-10-28 brings "a new, connected Copilot cloud
  experience", governed by a policy named "Copilot in the cloud"
  (https://github.blog/changelog/2026-10-28-work-from-anywhere-with-a-new-connected-copilot-cloud-experience/).
- The page at
  https://docs.github.com/en/copilot/concepts/agents/cloud-agent/about-cloud-agent
  now shows "GitHub Copilot on GitHub.com and GitHub Mobile". It calls
  "Copilot cloud agent plus Copilot Chat" the older experience.
- The API page still says "Copilot cloud agent"
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api).

Not known: whether assigning an issue still starts the agent the same way
(design section 7), whether the policy rename changes what the bootstrap
reads, and which name GitHub will keep. The factory did not rename to
"Copilot in the cloud", because no page says that name replaces the agent.

## What it must prove

- A sandbox run in `factory-sandbox`: assigning a job ticket starts the agent,
  and it opens a pull request (with SF-COPILOT-AGENT-1).
- The pages above, read again with the date, say which name is current; the
  design and the owner-words skill use that name.
