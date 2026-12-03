# SF-APP-ACTIONS-1: the owner acts from the app, and each action reaches GitHub

**OPEN.** Filed 2026-11-29 by SF-APP-1. Kind: code.

> **Open board** | Open work | 31 | **SF-APP-ACTIONS-1** | **The app only shows: the owner cannot approve, decide, pause or send back from it** |

## What it is

Design section 11 and design rule 1: the app writes the owner's actions to
GitHub (approve, decide, pause, set a version, send back). SF-APP-1 built the
app to read only. Your actions lists each job that waits for the owner, with
a link to its job ticket, and the owner acts on GitHub.

This item adds the writes. Each write lives in `src/app/external/` (CLAUDE.md
hard rule 2), and is a label or a comment that the coordinator reads. The app
moves no job: the coordinator acts on what the owner wrote (design rule 1).
The writes need the app's way to reach GitHub, so SF-APP-PROBE-1 comes first.

This item touches a risky path (AGENTS.md section 5: anything that writes to
GitHub), so the security pass reads it.

## What it must prove

- Each action is a dialog with Cancel and Escape (hard rule 10), and says
  what it writes before it writes.
- node tests drive each action with a stand-in for the write, and prove the
  exact label or comment it writes; a failed write shows Not known, never
  done (hard rule 13).
- In `factory-sandbox`, each action reaches GitHub and the coordinator acts
  on it.
- The security pass finds no MUST FIX.
- Added 2026-11-30 from the app review of what the owner can set: an action
  to change the work type of one job (design section 7 says the owner can do
  this in the app; SF-ROUTE-PIN-1 is the coordinator side), with its own
  node test and sandbox run.

## Added 2026-12-03 (SF-LOOPS-DESIGN-1)

Design section 3b gives the owner three things to do in Your actions: say
what "done" means when the decider is not sure, say yes or no to a proposed
rule, and answer a judgement question. This item stays the app's writes to
GitHub. The question document, its choices and its recommendation are
SF-JUDGEMENT-QUESTIONS-1. The proposed rules are SF-MEMORY-LOOP-1.
