# SF-QUEUE-AGENT-1: the decider sets each job's priority and difficulty and sends it to the Claude path or the GitHub Copilot path

**OPEN.** Filed 2026-12-03 from owner feedback. Kind: design.

> **Open board** | Open work | 5 | **SF-QUEUE-AGENT-1** | **The owner sets every job's priority by hand, and the three-loops picture leaves out how the decider orders and routes the job queue** |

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
