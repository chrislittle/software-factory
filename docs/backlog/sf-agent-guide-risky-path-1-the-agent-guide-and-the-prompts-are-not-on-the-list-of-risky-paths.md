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

## Done (2026-12-24)

**What changed.**

- AGENTS.md section 5 names two more risky paths: `docs/agent-guide.md`, and
  a prompt in `README.md` or `docs/user-guide.md`. A prompt is its
  `**Prompt: <task>**` line and the text block under it. Other text of the two
  files stays a change to documents.
- The sentence that exempts a change to documents makes an exception for the
  whole list. So does the heading of the independent review.
- The security-review skill and the agent `sf-security-reviewer` name both
  paths. Both files told the security pass to skip documents, so the pass
  would have read nothing. They now leave out only the other documents. The
  skill also says what to look for in the guide and in a prompt.
- Design section 16 and its table, `docs/architecture.md` and
  `docs/owner-actions.md` agree. The decided question left the open actions.
- `tools/Update-SfCopilotInstructions.ps1` ran.
- The text of the guide and of the prompts did not change. The product's own
  floor of risky paths did not change.

**Tests.** `tests/unit/AgentGuide.Tests.ps1` is new, with 30 tests.
`ReadmeQuickStart.Tests.ps1` already held the words of the prompts, the
commands of the guide, and that the first run of the install tool is plan
only. It held no rule of the guide. The new file holds:

- 31 rules of the guide, each as one whole line of its section: what the
  agent runs, the plan, what it asks first, the steps that only the owner
  does, no secret value, and what it never does;
- the order in each task that changes the target: the plan, the owner's yes,
  the change;
- each step that a prompt gives to the owner has its rule in the guide;
- the list of AGENTS.md section 5 and the places that repeat it.

Before the documents changed, 5 of the tests failed: each one on the list or
on a place that repeats it. The tests of the guide's rules passed at once,
because the guide has the rules. The mutation checks prove those tests.

**Mutation checks:** 58 applied, 58 caught. 31 removed one rule of the guide
each. 4 changed the order of a task or its step 4. 2 removed a step from a
prompt. 12 changed AGENTS.md, the skill, the agent or the design. 9 broke the
checks in the test file.

**What the test cannot find.** A new sentence that contradicts a rule that is
still there. The review and the security pass read for that.

**Filed.** SF-OWN-RULES-RISKY-PATH-1: `CLAUDE.md`, `AGENTS.md` and `.claude/`
are not on the list of this repository, and a target's floor has them.
