# SF-DECIDER-ASK-RECORD-1: who deletes the question and its workflow run makes the coordinator start the decider again

**OPEN.** Filed 2026-12-24 by SF-DECIDER-FIRE-1 (review finding). Kind: design and code.

> **Open board** | Open work | 94 | **SF-DECIDER-ASK-RECORD-1** | **An account with write access can delete the records of a question to the decider, and each new question costs Claude use** |

## What is wrong

Design section 6, How the coordinator asks the decider. The coordinator
knows that it asked from two records: its comment on the job ticket, and the
run of the decider workflow. An account with write access can remove both:

- it deletes or edits the comment, and it deletes the workflow run; or
- it deletes or edits the comment before GitHub lists the run.

Then the coordinator asks again, and the 30 minutes start again. Repeated,
this holds the job at To sort with no wait for the owner. It also starts a
paid run of the decider each time.

SF-COORDINATOR-IDENTITY-1 does not close it. That item gives the coordinator
its own login. Another account with write access can still delete or edit the
coordinator's comment.

## What to build

A record of "asked" that another account cannot remove. One candidate: the
coordinator adds a label before the question. GitHub then makes an issue
event with a time, and the event stays when somebody removes the label. No
source is read yet that an issue event cannot be deleted: read GitHub's page
first, and write its date in the design.

A second candidate: a limit on the starts of the decider for one job, or for
the target in one day, from a record outside the job ticket.

## What it must prove

- Design section 6 first: the record, its order with the question and the
  dispatch, and the source that says who can remove it.
- A test: the question and its run are deleted again and again. The decider
  starts one time, and the job waits for the owner 30 minutes after the
  first record. It replaces the test in `Coordinator.Tests.ps1` whose name
  starts with "OPEN (SF-DECIDER-ASK-RECORD-1)".
- A test: the question is deleted between the question and the dispatch, with
  the same end.
- A forged record cannot end a wait for the owner, and cannot hold the job
  longer than 30 minutes.
- A stop before and after the new write ends in one question and one start
  (hard rule 3).
