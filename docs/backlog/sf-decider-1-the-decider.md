# SF-DECIDER-1: the decider answers each judgement question from a fixed set, or says it is not sure

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 21 | **SF-DECIDER-1** | **No decider yet sorts an item at intake, so every item would wait for the owner** |

## What it is

Design section 6. The judgement steps, each with a fixed set of answers:

| Step | Answers |
|---|---|
| Intake | eligible / eligible, stops for the owner's layer-2 scan / not for the factory |
| Size | one job / a feature that needs a design |
| Version kind | patch / minor / major / none |
| Must or May | must / may |
| Routing, when rules tie | a work type |

First choice: a Claude Code routine, "Factory intake decider". The coordinator
fires it with the item ID; the routine writes its answer and a one-line reason
to GitHub (a label and a comment), or "not sure", and that change wakes the
coordinator. Second choice: the Claude API, from the plan's monthly API
credit. Third choice, to prove: GitHub Copilot CLI, for an owner with no
Claude (design section 3a).

The decider never decides a merge (CLAUDE.md hard rule 12).

## What it must prove

- The coordinator fires the routine and the answer comes back through GitHub;
  the same through the Claude API (design section 10, stage 1).
- The same through GitHub Copilot CLI: where it runs (not on a CI runner,
  design rule 3), that the answer comes back through GitHub, and that its
  answers stay inside the fixed set. The result is written here. If it fails,
  an owner with only GitHub Copilot has no decider, and every item waits for
  the owner at intake.
- The parser of an answer accepts only the fixed set: an empty, extra or
  unknown answer is "not sure", and the item waits for the owner (tests for
  each).
- Stage 3: before it sorts a real item, the decider is measured on a
  read-only copy of the target's done items whose outcome is known; the result
  is written here, and the owner decides whether it is good enough.
- The reason is one plain sentence (the owner-words skill).
