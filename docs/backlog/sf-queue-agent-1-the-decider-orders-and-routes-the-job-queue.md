# SF-QUEUE-AGENT-1: the decider sets each job's priority and difficulty and sends it to the Claude path or the GitHub Copilot path

**DONE 2026-12-04.** PR: feat/sf-queue-agent-1. Filed 2026-12-03 from owner feedback. Kind: design.

> **Open board** | Closed since this list was last checked | 1 | **SF-QUEUE-AGENT-1** | 2026-12-04. **The design now says that the decider proposes each job's priority, how a rule gives Easy or Hard, and how the rules choose the Claude path or the GitHub Copilot path** |

## What it is

The owner said on 2026-12-03: "the way you drew the decider is ONLY for
feedback. isn't the job queue also managed by an agent as to what items in
the queue are priority, easy vs hard (and eventually split that work into
different paths via claude or GHCP (if you do both tools)?" The "How a job
moves" picture shows intake by the decider; the three-loops picture does
not.

Today the design gives the decider some queue steps (section 6): intake,
size (one job or a feature to split), version kind, Must or May, and routing
when the rules tie. Routing by scope, risk and complexity is SF-JOB-FACTS-1.
But:
- section 4b says the owner sets each job's priority label by hand. That
  does not match the owner's end-state role (section 3b), where the owner
  decides only when the decider is not sure;
- no decider step says how hard a job is;
- no picture shows the split into a Claude path and a GitHub Copilot path.

## What it must prove

- docs/design.md section 4b changes: the decider proposes each job's
  priority (top, high, normal, low or not sure), with a one-line reason. The
  owner sees it only when the decider is not sure, and can change any
  priority at any time. "Fixed first, always" stays a rule, never a decider
  answer.
- Section 6 has a step for difficulty, tied to the job facts of
  SF-JOB-FACTS-1 (scope, risk, complexity), with a fixed set of answers and
  "not sure".
- Routing sends each job to a work type by the rules, using the job facts:
  to the Claude path, the GitHub Copilot path, or either, when the target
  has both tools (SF-TOOL-PARITY-1). The design says how the rules choose
  between the two paths (for example tool limits, cost, risk or a proven
  record), and that a tie is the decider's answer.
- The whole-factory picture (SF-README-ONE-PICTURE-1) keeps intake from
  "How a job moves" and adds the decider's priority and difficulty and the
  split into the two paths.
- An item for each part that is not built, with the schema change for any
  new label.

## Done (2026-12-04)

**What changed.** The design only, in `docs/design.md`:

- Section 4b: the decider proposes the priority of each job at intake (top,
  high, normal, low or not sure), with a one-line reason. The owner gets a
  judgement question only when the decider is not sure, and can change any
  priority at any time. The decider never replaces a priority label that is
  on the job ticket. No priority is a default: a job ticket with no priority
  label, or with two, is Not known. "Fixed first, always" is a rule of the
  coordinator, never a decider answer.
- Section 6: three rows for the queue (Priority, Difficulty, Routing when
  rules tie), each with a fixed set of answers and "not sure", and a
  paragraph for each.
- Section 7: "The difficulty of a job", a table that gives Easy, Hard or
  Not known from scope, risk and complexity (SF-JOB-FACTS-1). The decider
  answers only the complexity, and it can raise the risk. The difficulty is
  shown, never stored.
- Section 7: "The Claude path and the GitHub Copilot path". Six rules, in
  order: what the job needs, the owner's choice, tool limits, the proven
  record, cost, and a tie that the decider answers with one of the tied
  work types.
- Section 12: one row with the owner's words of 2026-12-03.

**Why the change is the design only.** Four reasons, each read in the code
on 2026-12-04:

- The scope freeze of design section 14.10 lets no new part start before
  SF-FLOWS-1.
- The decider has no code (SF-DECIDER-1), and no code reads a priority
  label: only the bootstrap makes the four labels (`BootstrapPlan.ps1`).
- Nothing writes or reads the job facts (SF-JOB-FACTS-1,
  SF-ROUTE-INPUTS-1). Routing still reads the size label
  (`JobRouting.ps1`).
- No label name changes, and the difficulty has no label. So no schema
  changes in this pull request. Each schema change that the design needs
  is named in the item that builds its part.

**Decisions made here, which the owner can change** (design section 12
says that they are recommendations):

- No priority is a default. Before, `priority:normal` was the default.
- "Difficulty" is not a new fact beside the complexity of SF-JOB-FACTS-1
  (decided by the owner on 2026-11-30). It is one word from the three
  facts, so one meaning keeps one word.
- A job goes to the other path of the same place while its first path has
  no room. It still never goes to another place because one place is full.
- An easy job reads the cost before the record. A hard job reads the
  record before the cost.
- The three values of the record (the last 20 jobs, at least 5, a lead of
  10 points) are a first proposal. No measurement gave them.

**Tests.** None added: no code changed. The gates of the full suite read
the changed documents (the ledger, the factory words, source hygiene, no
live identifiers, the product names). Full suite after the merge of
`origin/main`: the first run had 3189 passed and 1 failed, the product
names gate (below). After the fix, the second run was green: 3190 Pester
tests passed, 0 failed, and the 8 node test files passed.

**Mutation checks.** 0 applied, 0 caught: the change adds no rule in code.

**Found on the way.**

- The complexity answer `routine` of SF-JOB-FACTS-1 is also the old name of
  a Claude product, and the product names gate refused it in the design.
  The design writes the answer words in code spans. SF-JOB-FACTS-1 now holds
  the choice of the word that the owner reads.
- The bootstrap's label description says "The owner set the priority". It
  stays true until the decider writes a label. SF-PRIORITY-DECIDER-1
  changes it.
- Design section 4 lists the labels of a job ticket with no `priority:`
  label. This branch does not own that section. SF-PRIORITY-DECIDER-1 adds
  it.
- Design section 9 lists the settings, and it does not name the new ones
  (the rule for each priority, the path for easy and for hard jobs, the
  three values of the record). This branch does not own that section. Each
  new item adds its own line.
- `spendLimits` in the settings file has no limit for a builder run. Rule 3
  of the path rules needs one, or another fact to read. SF-ROUTE-PATHS-1
  finds it first.

**Left out, each with its item.**

- The decider's priority step, its settings rule and the app's part:
  SF-PRIORITY-DECIDER-1.
- The function that gives Easy or Hard, in the module and in the app:
  SF-DIFFICULTY-1.
- The path rules, the registry and settings fields, and the tie step:
  SF-ROUTE-PATHS-1.
- The proven record of each path: SF-PATH-RECORD-1.
- The whole-factory picture with the queue part: it belongs to
  SF-README-ONE-PICTURE-1, which already names it. This item drew no
  picture.

Notes were added to SF-PRIORITY-1, SF-DECIDER-1, SF-JOB-FACTS-1,
SF-ROUTE-INPUTS-1, SF-INTAKE-1, SF-TOOL-PARITY-1 and
SF-README-ONE-PICTURE-1.
