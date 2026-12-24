# SF-AGENT-GUIDE-RISKY-PATH-1: the agent guide and the prompts are not on the list of risky paths

**DONE 2026-12-24.** PR: docs/sf-agent-guide-risky-path-1-add-to-the-risky-paths. Filed 2026-12-04 by SF-AGENT-INSTALL-1. Kind: rules. The owner decided on 2026-12-10 (SF-OWNER-DECISIONS-1): add the three places to the list.

> **Open board** | Closed since this list was last checked | 1 | **SF-AGENT-GUIDE-RISKY-PATH-1** | 2026-12-24. **A change to the agent guide or to a prompt gets the independent review and the security pass, and a test holds the rules of the guide** |

## The owner's decision (2026-12-10, SF-OWNER-DECISIONS-1)

The owner chose the first choice below: add the agent guide and the prompts
to the list of risky paths. The owner answered "agree" to that
recommendation.

## What is wrong

AGENTS.md section 5 lists the paths that get a security pass. One of them is
a cloud scheduled task prompt or a worker start script that can act.
`docs/agent-guide.md` and the prompts in `README.md` and
`docs/user-guide.md` are text of the same kind (design section 16). An
agent on the owner's PC follows them, and that agent acts with the owner's
`gh` sign-in. A change that removes "show the plan first", or that adds a
command, reaches each owner who copies the prompt. Today such a change is a
change to documents only, and AGENTS.md section 5 lets it through with no
review.

## The choices

- **Add the three places to the list** (recommended). A change to the
  guide, or to a prompt, gets the independent review and the security pass.
  A change to other text of the README stays a change to documents.
- **Leave the list as it is.** The test of the prompts holds the words that
  a prompt must have. It does not read the guide's rules.

## What it must prove

- AGENTS.md section 5 names the agent guide and the prompts, or the item
  records the owner's decision to leave them out.
- If they are named: the security-review skill names them too, and
  `tools/Update-SfCopilotInstructions.ps1` is run.
- A test holds the rules of the guide that a prompt depends on: the plan
  before a change, the steps that only the owner does, and no secret value.
