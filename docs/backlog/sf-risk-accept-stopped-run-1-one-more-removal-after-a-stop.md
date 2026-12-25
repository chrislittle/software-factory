# SF-RISK-ACCEPT-STOPPED-RUN-1: a stopped run and an old title change cost the owner one more removal

**OPEN.** Filed 2026-12-25 by SF-STATUS-NO-ITEM-1. Kind: code.

> **Open board** | Open work | 152 | **SF-RISK-ACCEPT-STOPPED-RUN-1** | **The owner accepts a normal risk two times if the first run stopped before the status and the title changed before** |

## What is wrong

The decider is not sure of the risk, and the title of the job ticket changed
at some time before. The first run writes `factory:needs-owner` and stops
before it writes the status comment. The next run finds the label on and
writes the reason of the doubt, but the reason does not name the change of the
title. The owner removes the label. The next run then waits again, with a
reason that names the change. The second removal accepts the risk.

This is the safe side: no job gets less review. The same extra removal comes
when the label was on for another cause before the first reason of the doubt.

One more case costs the owner the same extra removal, with no change of the
title. It was seen in the fake GitHub, not on GitHub. The label is on for
another cause, and the job ticket has no scope or complexity label:

- The run that finds the label on writes no label, but its reason says "The
  coordinator wrote the other job facts." That is not true yet.
- The owner removes the label. The next run accepts the risk and writes the
  other facts. Its status then shows no wait, so the next step of the same run
  no longer finds the acceptance, and the job waits again.

The reason must not name the change while the label is on for the title. An
owner who corrects a title and removes the label would then accept the risk
(design section 4, The decider is not sure of the risk).

## What it must prove

- A stop between the label and the status, with a title that changed before the
  label came on: one removal by an owner accepts the risk.
- The label is on for another cause and the other facts have no label: the
  reason says only what the coordinator wrote, and one removal by an owner
  accepts the risk.
- A run between the corrected title and the removal still accepts nothing, both
  when the doubt was there first and when the title was bad from the start.
- A mutation check for each rule.
