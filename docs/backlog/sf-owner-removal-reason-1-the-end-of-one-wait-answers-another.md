# SF-OWNER-REMOVAL-REASON-1: the end of a wait for the title also answers another wait

**OPEN.** Filed 2026-12-25 by SF-STATUS-NO-ITEM-1. Kind: code.

> **Open board** | Open work | 151 | **SF-OWNER-REMOVAL-REASON-1** | **An owner who corrects a title and removes the wait label also starts another decider question or merge run** |

## What is wrong

Three parts read the last removal of `factory:needs-owner` by an owner as the
owner's answer to their own wait. They do not see that the owner read another
reason: the reason of a title with no item ID, which is in one plain comment
and in the app, and not in the status comment (design section 4, A title with
no item ID).

| The part | What the removal does | What stays safe |
|---|---|---|
| The question to the decider (`Get-SfDeciderSeries`) | starts a new series, so the coordinator can ask the decider one more time | the answer rules and the pause |
| The ask for a merge run (`Get-SfMergeRunAsk` with `-After`) | lets the coordinator ask the merge workflow one more time after a run that ended | the guard still needs each proof for the exact commit |
| The lock notes (`Get-SfLockNotKnownReport`) | starts the count of the lock notes again, so the owner hears of the lock 3 notes later | no step runs with a lock that is Not known |

None of them lets a job pass a check. The cost is one more decider question,
one more merge run, or a later report. The acceptance of a normal risk had the
same fault, and SF-STATUS-NO-ITEM-1 corrected it.

These parts do not have the fault: the owner wait, the round and the work type
labels (`Get-SfJobLabelRules`) and the owner wait of the merge proof. They
read who changed the label. The step table then checks each cause again.

## What it must prove

- For each of the three parts, a run with a corrected title and one removal
  does what a decision says: the same as now, or a new wait with its own
  reason. The design says which one.
- If the behaviour changes, a normal answer with no title change still works.
- A stop at each write ends in one correct state, with both lock choices.
- A mutation check for each rule.
