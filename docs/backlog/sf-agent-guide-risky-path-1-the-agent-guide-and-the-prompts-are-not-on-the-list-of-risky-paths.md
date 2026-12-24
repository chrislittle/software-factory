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

**Tests.** `tests/unit/AgentGuide.Tests.ps1` is new, with 43 tests.
`ReadmeQuickStart.Tests.ps1` already held the words of the prompts, the
commands of the guide, and that the first run of the install tool is plan
only. It held few of the guide's rules. The new file holds:

- 40 rules of the guide. 34 are whole lines and 6 are whole sentences inside
  a longer line;
- each line of "What only the owner does" and of "What you never do", and
  each sentence of the guide that says "never". A line or a sentence that is
  not on the test's list fails;
- the order in each task that changes the target: the plan-only run, the step
  that shows the plan, the owner's yes, the change;
- each step that a prompt gives to the owner has its rule in the guide;
- the list of AGENTS.md section 5, the heading of the independent review, and
  the places that repeat the list.

Before the documents changed, 5 of the tests failed: each one on the list or
on a place that repeats it. The tests of the guide's rules passed at once,
because the guide has the rules. The mutation checks prove those tests.

**Mutation checks:** 81 applied, 81 caught, on the test file after review
round 1.
40 removed one rule of the guide each. 7 changed a task or added a line to
the guide. 2 removed a step from a prompt. 13 changed AGENTS.md, the skill,
the agent or the design. 19 broke the test file's own checks or list.
After the re-check, 8 more applied and 8 caught, on the changed check of the
list. Two of the 8 repeat a mutation of round 1.

**What the test does not hold.**

- A new sentence with no "never", in another section, that contradicts a rule.
- Each other line of the guide. In "What you do by yourself" and "What you
  ask the owner first" it holds only the lines about the plan, the cost and a
  choice that is not proven. A "Do not" sentence in a task is held only when
  it is on the list.

The review and the security pass read for these.

**Review round 1 (FIX FIRST: 1 to fix, and notes).**

- Three rules could leave the guide with every test green: no edit in the
  factory folder, and the two about a token. The test holds them now. It also
  compares its list with the guide. A read for that check gave 4 more rules
  for the list: the key of the decider's App, action 14, the sign-in of `gh`, and
  the owner's answer of an update.
- The order check did not need the step that shows the plan. It does now.
- "Use only the target that the owner named" and the heading of the
  independent review were held by no test. Both are held now.
- SF-OWN-RULES-RISKY-PATH-1 needs a decision. It moved to Waiting on the
  owner, and `docs/owner-actions.md` has action 19.
- The review-traps skill has the new kind: a hand-picked list that nothing
  compares with its section.

**The re-check (SHIP, 2 Low notes, both fixed).**

- The check of the list read "never" inside an HTML comment, and 7 tests
  failed for a false reason. It leaves comments out now. Its message names the
  list for a rule and the list for a fact about a part of the factory.
- A fact was matched by its start only, so a second "never" at its end passed.
  The whole sentence must match now.

**Filed.** SF-OWN-RULES-RISKY-PATH-1: `CLAUDE.md`, `AGENTS.md` and `.claude/`
are not on the list of this repository, and a target's floor has them.
