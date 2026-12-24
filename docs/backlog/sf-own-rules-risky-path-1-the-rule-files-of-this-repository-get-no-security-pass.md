# SF-OWN-RULES-RISKY-PATH-1: the rule files of this repository are not on its list of risky paths

**DONE 2026-12-24.** PR: docs/sf-own-rules-risky-path-1-rule-files-get-the-security-pass. Filed 2026-12-24 by SF-AGENT-GUIDE-RISKY-PATH-1. Kind: rules. The owner decided on 2026-12-24: add the three names to the list.

> **Open board** | Closed since this list was last checked | 1 | **SF-OWN-RULES-RISKY-PATH-1** | 2026-12-24. **A change to `CLAUDE.md`, `AGENTS.md` or `.claude/` of the factory's own repository gets the independent review and the security pass** |

## The owner's decision (2026-12-24)

The owner chose the first choice below: add `CLAUDE.md`, `AGENTS.md` and
`.claude/` to the list of risky paths. The owner answered "yes" to that
recommendation in the conversation of the build session.

## What is wrong

AGENTS.md section 5 has the list of risky paths of this repository. The list
does not name `CLAUDE.md`, `AGENTS.md` or `.claude/`. A change to one of them
is a change to documents only, so it needs no independent review.

These files say what each builder, reviewer and security reviewer does. A
change that removes a risky path from the list is itself on no risky path.
Some changes reach the list by a side effect: a change to the "Every task"
block, to a hard rule's title or to a skill's description also changes
`.github/copilot-instructions.md`, and `.github/` is on the list.

For a target, the floor of risky paths has these files (design section 5,
Merging). So each target has a stronger rule than the factory's own
repository.

## The choices

- **Add `CLAUDE.md`, `AGENTS.md` and `.claude/` to the list** (recommended).
  Each change to a rule file then gets the review and the security pass. The
  cost is one review and one security pass for each such change.
- **Leave the list as it is.** The tests hold a few of the rules, and nothing
  reads the others.

## What it must prove

- The item records the owner's choice.
- If the files are named: AGENTS.md section 5, the security-review skill and
  the agent `sf-security-reviewer` name them, and no sentence tells the
  security pass to skip them as documents.
- `tests/unit/AgentGuide.Tests.ps1`, or a test beside it, fails when one of
  the three names leaves the list.

## Done (2026-12-24)

**What changed.**

- AGENTS.md section 5 names the rule files of this repository as one risky
  path: `CLAUDE.md`, `AGENTS.md`, and each file in `.claude/`. That folder has
  the skills and the saved agents today. A settings file there counts too.
- No edit is too small. A branch that adds one entry to
  `.claude/skills/review-traps/SKILL.md` gets the review and the security
  pass. This is also true when the review of that branch asked for the entry.
  So a branch on no other risky path can get a security pass late.
- A work item file in `docs/backlog/` stays a change to documents.
- The security-review skill and the agent `sf-security-reviewer` name the rule
  files, and the pass does not skip them as documents. The skill says what to
  look for in them. The reviewer can load its own rules from the files that
  the branch changes. So it also reads each file as it was before the branch,
  and judges the change by that text.
- AGENTS.md section 0, design sections 12 and 15, `docs/architecture.md` and
  `docs/owner-actions.md` agree. Owner action 19 is in Done.
- `tools/Update-SfCopilotInstructions.ps1` ran.
- The product's own floor of risky paths (`Get-SfRiskyPathFloor`) did not
  change.

**Tests.** `tests/unit/AgentGuide.Tests.ps1` holds the entry of the list word
for word, and each of the three names. It refuses a second sentence about an
exemption in the section. It holds the skill, the agent and the design row.
Before the documents changed, 7 of its tests failed for that reason.

**Mutation checks:** 22 applied, 22 caught. 9 changed AGENTS.md: each of the
three names removed, only the skills of `.claude/`, an exception for a small
edit, an exception for an entry that the review asked for, a work item file as
a rule file, the old exemption, and a second exemption. 5 changed the skill,
4 the agent and 1 the design row. 3 broke the test's own checks. The first run
caught 21: no test held the line of the agent that reads the older text. That
line has a test now, and the mutation is caught.

**Full suite.** 7575 passed, 0 failed, 3 skipped. The node tests passed: 11 files.

**What the test does not hold.** The new sentence of AGENTS.md section 0. It
repeats section 5.

**Filed.** SF-OWN-RULES-RISKY-PATH-2 (owner action 21): the agent files that
the install writes into a target, the decider's prompt, and the rule files of
other agent tools are not on the list.
