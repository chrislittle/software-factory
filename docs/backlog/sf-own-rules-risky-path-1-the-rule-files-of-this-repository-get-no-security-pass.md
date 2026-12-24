# SF-OWN-RULES-RISKY-PATH-1: the rule files of this repository are not on its list of risky paths

**DONE 2026-12-24.** PR: docs/sf-own-rules-risky-path-1-rule-files-get-the-security-pass. Filed 2026-12-24 by SF-AGENT-GUIDE-RISKY-PATH-1. Kind: rules. The owner decided on 2026-12-24: add the three names to the list.

> **Open board** | Closed since this list was last checked | 1 | **SF-OWN-RULES-RISKY-PATH-1** | 2026-12-24. **A change to `CLAUDE.md`, `AGENTS.md` or `.claude/` of the factory's own repository gets the independent review and the security pass** |

## The owner's decision (2026-12-24)

The question, in the conversation of the build session: "Should I add
`CLAUDE.md`, `AGENTS.md` and `.claude/` to the risky paths, so that a change to
them gets the review and the security pass?" The owner answered "yes". The
decision ends there.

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
- AGENTS.md applies the decision with two more sentences. They are not the
  owner's words. No edit is too small: a branch that adds one entry to
  `.claude/skills/review-traps/SKILL.md` gets the review and the security
  pass. A work item file in `docs/backlog/` stays a change to documents.
- The security-review skill and the agent `sf-security-reviewer` name the rule
  files, and the pass does not skip them as documents.
- Design sections 12 and 15, `docs/architecture.md` and
  `docs/owner-actions.md` agree. Owner action 19 is in Done.
- `tools/Update-SfCopilotInstructions.ps1` ran.
- The product's own floor of risky paths (`Get-SfRiskyPathFloor`) did not
  change.

**Tests.** `tests/unit/AgentGuide.Tests.ps1` holds the entry of the list word
for word, and each of the three names. It holds the skill, the agent and the
design row. It also refuses a second exemption in the two sections of the
review and the security pass. That check knows these words only: "exempt", and
"no", "not need", "without" or "skip" before "review" or "security pass" in one
sentence. Before the documents changed, the tests of the list, the skill, the
agent and the design row failed.

**Mutation checks:** 21 applied, 21 caught, on the text after review round 1.
10 changed AGENTS.md: each of the three names removed, only the skills of
`.claude/`, an exception for a small edit, a work item file as a rule file, the
old exemption, and a second exemption in three forms. 3 changed the skill, 3
the agent and 1 the design row. 4 broke the test's own checks.

**Full suite,** before review round 1: 7575 passed, 0 failed, 3 skipped. The
node tests passed: 11 files.

**Review round 1 (FIX FIRST: 3 to fix, and a note).**

- The design and the test recorded more than the owner decided. The owner's
  part now ends at the question and the "yes".
- Owner action 21 asked less than its item, and stated as a fact what "can be
  read as" a change to documents. It asks the same now.
- Design section 15 counts the rows of section 12 that name it. The new row
  made that count false. The new row does not name section 15 now.
- The branch had rules beside the decision: a rule file judged by its text
  before the branch, and a list of defects in the skill. They are out. They are
  choices for the owner in SF-OWN-RULES-RISKY-PATH-2.
- The check for a second exemption knew only "exempt". It knows more words now.

**Filed.** SF-OWN-RULES-RISKY-PATH-2 (owner action 21): more files that give an
agent its rules, a changed rule that can judge itself, what the pass looks for,
and an entry added after the verdict.
