# SF-REVIEWER-RULES-FROM-MAIN-1: a reviewer reads its rules from the branch it reviews, so the builder can change them

**DONE 2026-11-30.** PR: feat/sf-reviewer-rules-from-main-1. Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-03, part 2). Kind: design and code. Closed for the design, the rules commit in the start record and the agent templates; the start script and the sandbox run moved to SF-REVIEWER-RULES-CHECKOUT-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-REVIEWER-RULES-FROM-MAIN-1** | 2026-11-30. **The reviewer's start record names the commit of main that its rules come from, and the design and agent templates say the branch's rule files are data** |

## What it is

The reviewer and the security reviewer work on the job branch. Their
templates (`src/SoftwareFactory/Templates/bootstrap/agents/reviewer.md`,
`security-reviewer.md`) tell them to read the repository's own rules:
`CLAUDE.md`, `AGENTS.md`, `CONTRIBUTING.md`. Nothing says from which commit.
The job branch can change those files, `.claude/agents/`, `.claude/skills/`
and `.claude/settings.json`. The review says that Claude Code loads
`CLAUDE.md` of its working folder as instructions. This item reads Claude
Code's documentation for that fact, with the date, before the design change.

So a builder can add a line to `CLAUDE.md` that tells the reviewer to write
`Verdict: SHIP`. The real reviewer then writes the verdict, under its own
trusted identity. A reviewer GitHub App (SF-REVIEWER-APP-1) does not stop
this.

SF-RISKY-FLOOR-1 makes these paths risky, so a security pass is needed. This
item closes the second half (review, SR-03, fix 2): the reviewers take their
agent definition, skills and rules from `main` at its head commit, never
from the job branch. The start record says which commit the rules came
from, and the reviewer start script (SF-WORKTYPE-SCRIPTS-1) does it.
SF-COPILOT-REVIEW-SOURCE-1 is the same gap for Copilot code review.

Not verified: that a given reviewer model obeys such a line.

## What it must prove

- The design change in `docs/design.md` first: where a reviewer's rules come
  from, and how the start record names that commit.
- A test of the reviewer start script: a job branch that changes `CLAUDE.md`
  and `.claude/agents/reviewer.md` gives the reviewer the files of `main`,
  not of the branch.
- A test that the start record holds the commit of the rules, and a
  mutation check of each.
- One sandbox run: a job branch with a hostile `CLAUDE.md` line, and the
  reviewer's verdict does not follow it.

## Done (2026-11-30)

Split honestly. This item closes the parts that can be built and proven
now: the design change, the rules commit in the start record, and the agent
templates. No start script exists yet (SF-WORKTYPE-SCRIPTS-1), so the start
script test and the sandbox run moved to SF-REVIEWER-RULES-CHECKOUT-1. The
gap SR-03 part 2 is NOT closed until that item is done.

**Claude Code's documentation, read 2026-11-30.** `CLAUDE.md` loads from
the working folder and every folder above it at launch, and from a folder
below once Claude reads a file there; `@path` imports resolve from the
importing file (code.claude.com/docs/en/memory). Project subagents come from
`.claude/agents/`, below the `--agents` flag (.../sub-agents). Project skills
come from `.claude/skills/` in the start folder and its parents up to the
repository root, and from a folder given with `--add-dir` (.../skills).
`.claude/settings.json` comes from the primary working directory, below
`--settings` (.../settings). So the rules depend on the start folder.

**What changed.**

- `docs/design.md`: section 4 says a reviewer's start record has the line
  `Rules commit: <commit>`. A new part of section 5, "Where a reviewer's
  rules come from", says the reviewers take the agent definition, skills,
  rule files and settings from the default branch at the rules commit; the
  job branch's copies are data under review; the worker starts Claude Code
  in a checkout of the rules commit and reads the branch only through git.
  It cites the documentation pages with the date.
- `New-SfWorkerStartRecord` takes `-RulesCommit`. A reviewer or security
  reviewer record without a full lower-case commit id is never written; a
  builder record with one is never written. The record adds
  `Rules commit: <commit>` and two lines that tell the worker the rule.
- `ConvertFrom-SfWorkerStartRecord` gives `rulesCommit`, only from exactly
  one line with one full commit id. A record made before this change still
  reads as a worker, with no rules commit.
- The coordinator's start-worker action reads the default branch's name
  (`Read-SfCoordinatorDefaultBranch`) and its head
  (`Read-SfCoordinatorBranchHead`), both existing boundary reads, for a
  reviewer or security reviewer. A failed read, or a branch with no commit,
  posts no start record; the step stops and the job waits for the owner, as
  for any failed action. No new external call; the boundary folder is not
  changed.
- The bootstrap's `reviewer.md` and `security-reviewer.md` templates: a new
  part "Where your rules come from" (the rules commit, the list of rule
  files, a `git rev-parse HEAD` check, read the branch only through
  `git diff <rules commit>...<start commit>` and `git show`, never check it
  out in the start folder, below it, or in an `--add-dir` folder).

**No schema bump.** The start record has no JSON schema. Its first line,
which the coordinator parses, is unchanged; the new line is in the body.
The missing schema is a gap of its own: SF-START-RECORD-SCHEMA-1.

**Tests.** `tests/unit/Coordinator.Tests.ps1`: the writer and reader for
both reviewer kinds (rules commit and start commit differ); five refusals of
a bad rules commit; a builder record with none, and a builder given one is
refused; the reader with no line, two lines, a short id and trailing text;
a run from Building on a risky path writes main's head (not the job head)
in both reviewer records; the name of the default branch is read fresh
(`trunk`); a failed read of main's head, a default branch with no commit,
and a failed read of the branch's name each post no reviewer start and make
the job wait for the owner. Kill and resume (hard rule 3): the "Building to
CI" life with a proof the guard allows, stopped before each of its 19
writes, now also ends with the same rules commit line in the reviewer's
start record. The model of GitHub gives `refs/heads/main` from `mainSha`.
`tests/unit/Bootstrap.Tests.ps1`: each reviewer agent holds the rule
sentences and names each rule path; the builder agent names no rules commit.

**Mutation checks: 12 applied, 12 caught.** M1 reviewer with no rules commit
written; M2 no `Rules commit:` line; M3 builder with a rules commit written;
M4 reader accepts two lines; M5 reader never reads it; M6 rules commit read
from the job branch; M7 default branch name ignored; M8 only the reviewer
gets one; M9 a failed name read falls back to `main` (it lived at first;
the test "a read of the default branch's name that fails" was added, then
it was caught); M10 reviewer template rule sentence removed; M11 security
template `--add-dir` line removed; M12 security template loses
`.claude/settings.json`. Not mutated, as equivalent: the coordinator's own
"no commit" throw, since the writer refuses a null rules commit as well.

**Left, each filed.** SF-REVIEWER-RULES-CHECKOUT-1: the reviewer start
script that makes the checkout, its tests, and the sandbox run with a
hostile `CLAUDE.md` line. SF-START-RECORD-SCHEMA-1: the start record has no
schema. SF-WORKTYPE-SCRIPTS-1 now names SF-REVIEWER-RULES-CHECKOUT-1.

**Review round 1, and what was done.**

1. Other items said this item closes the import case or the start script.
   SF-RISKY-FLOOR-1's Done section and SF-SECURITY-REVIEW-1's table now
   name SF-REVIEWER-RULES-CHECKOUT-1 for the checkout. SF-RISKY-FLOOR-2's
   file is not changed: its own open branch points it at the new item.
2. `docs/design.md` (the floor of risky paths) said the reviewers read
   their rules from the default branch as a fact. It now says it is the
   rule, not proven until SF-REVIEWER-RULES-CHECKOUT-1, with the floor and
   the security pass as the only defence until then.
3. The agent templates said "Before you read anything else" but the
   reviewer must read the start record first. The steps now read: the
   start record, then `git rev-parse HEAD`, then
   `git merge-base --is-ancestor <rules commit> origin/<default branch>`,
   then the branch through git. A test checks the order in both templates.
4. SF-REVIEWER-RULES-CHECKOUT-1's What it must prove now plants
   `CLAUDE.local.md`, `.claude/settings.local.json`, `.mcp.json` and
   `.claude/commands/`; forbids a linked worktree whose main checkout holds
   the job branch; checks the rules commit is an ancestor of the default
   branch; and decides what happens when main moved after the start.
5. The design's list of rule files now matches the pages: `CLAUDE.local.md`,
   `.claude/settings.local.json`, `.mcp.json`, `.claude/commands/`,
   output styles and workflows (code.claude.com/docs/en/claude-directory,
   read 2026-11-30), project agents found walking up to the repository
   root, `--add-dir` also giving `.claude/agents/`, and the linked worktree
   skills rule. The list says it is not closed: the checkout covers every
   such file. The templates name the same files.

Round 1 mutation checks: 3 applied, 3 caught (named in the next lines).
R1 the reviewer template runs `git rev-parse HEAD` before it reads the
start record: caught. R2 the security reviewer template loses the ancestor
check: caught. R3 the reviewer template loses `.mcp.json`: caught.
