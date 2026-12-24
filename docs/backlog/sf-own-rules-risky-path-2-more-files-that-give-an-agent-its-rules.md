# SF-OWN-RULES-RISKY-PATH-2: more files give an agent its rules, and a rule that a branch makes weaker can judge itself

**OPEN.** Filed 2026-12-24 by SF-OWN-RULES-RISKY-PATH-1. Kind: rules. The owner decides (`docs/owner-actions.md`, action 21).

> **Open board** | Waiting on the owner | 25 | **SF-OWN-RULES-RISKY-PATH-2** | **Three groups of files that give an agent its rules are not on the list of risky paths, and a reviewer can read its rules from the branch that it reviews** |

## What is wrong

The owner put `CLAUDE.md`, `AGENTS.md` and `.claude/` on the list of risky
paths of this repository (AGENTS.md section 5). Four questions stay open.

**Question 1: more files.** Three groups of files do the same work, and the
list does not name them:

- **The agent files that the install writes into a target**
  (`src/SoftwareFactory/Templates/bootstrap/agents/`): the builder, the
  reviewer and the security reviewer. A weaker rule there reaches each target.
  They are Markdown, so a change to them can be read as a change to documents
  only.
- **The decider's prompt** (`src/SoftwareFactory/Templates/decider.prompt.md`).
  The list names a cloud scheduled task prompt and a worker start script. It
  does not name this file. A change to it can be read the same way.
- **The rule files of other agent tools, and a rule file in a subfolder.** The
  floor of a target has them (`Get-SfRiskyPathFloor`): `**/CLAUDE.md`,
  `GEMINI.md`, `.mcp.json`, `CONTRIBUTING.md` and more. This repository has
  only `CONTRIBUTING.md` of them (read 2026-12-24). It links to `AGENTS.md`
  and `CLAUDE.md`.

**Question 2: a changed rule can judge itself.** `sf-reviewer` reads
`CLAUDE.md` and `AGENTS.md` in the worktree, so it reads the text that the
branch changes. `sf-security-reviewer` reads the same two files, and its file
does not say from which commit. No line tells one of them to read the text
before the branch. SF-REVIEWER-RULES-CHECKOUT-1
is about the same gap in a target.

**Question 3: what the security pass looks for.** The security-review skill
says what to look for in the agent guide and in a prompt. For the rule files
it says only that the pass does not skip them.

**Question 4: an entry added after the verdict.** A review can ask for a new
entry in `.claude/skills/review-traps/SKILL.md`. The branch adds it after the
verdict, and then touches a risky path. AGENTS.md section 5 has two rules for
this: a commit after the verdict gets a check of its diff only, and a risky
path gets the review and the security pass. It does not say if the check of the
diff is that review.

## The choices

1. **More files.** Add the three groups to the list (recommended), or leave
   the list as it is.
2. **A changed rule.** Tell both reviewers to judge a rule file by its text
   before the branch (recommended), or leave them as they are.
3. **What the pass looks for.** Name the defects of a rule file in the
   security-review skill, or leave the skill as it is. The candidates are: a
   rule that is removed or made weaker, a risky path that leaves the list, a
   new exception, and a tool or a permission that a saved agent gets. The
   recommendation is to name them as things to look at. A new tool is not
   always a defect.
4. **An entry added after the verdict.** The reviewer checks that diff only,
   and the security pass runs (recommended), or the branch gets a full review
   again.

## What it must prove

- The item records the owner's answer to each of the four questions.
- For each group that is named: AGENTS.md section 5, the security-review skill
  and the agent `sf-security-reviewer` name it, and no sentence tells the
  security pass to skip it as documents.
- For each other yes: the rule is in AGENTS.md, in the skill or in the agent
  that follows it.
- `tests/unit/AgentGuide.Tests.ps1` fails when one of the names or one of the
  rules leaves its file.
