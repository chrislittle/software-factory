# SF-WAIT-REASON-NO-ROUND-1: a job that waits because of its label mix gives the owner no new reason

**OPEN.** Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1 (review round 4). Kind: code.

> **Open board** | Open work | 145 | **SF-WAIT-REASON-NO-ROUND-1** | **When the labels of a job do not fit, the user guide does not tell the owner what to do** |

## What is wrong

`Get-SfNextStep` makes a job wait for the owner when the labels do not fit:
two state labels, no state label, two round labels, no round label where one
is necessary, or two work type labels. It then writes the label
`factory:needs-owner` and no status comment, because the labels give no state
or no round to write (`canWriteStatus`). The status comment keeps its old
reason, such as "A worker runs.", and `needsOwner` false. The app then says
that the status comment gives no reason (SF-STOP-OLD-REASON-1 has the same
words for another cause: a write that failed). The owner sees that the job
waits, and not why. The user guide has no row for it.

SF-OWNER-LABEL-RULE-1 closed this for its own stops only: the status comment
keeps its state and round, and gets the reason. The code for that
(`-BaseStatus` of `Build-SfNextStepResult`) can serve the other stops too.

No worker starts and no merge opens in this case.

**Smaller since 2026-12-25** (SF-READ-WAIT-TIME-1). The step table now writes
the label problem in the status comment, with `needsOwner` true and the state
and round that the comment had. Step table tests hold that for two state
labels, no state label, two round labels, no round label and two work type
labels. Whole runs hold it after a read wait for two round, two work type and
two state labels. What is left: the rows of the user guide, a whole run for
the other mixes, and a job ticket with no status comment. There the app still
says that the status comment gives no reason.

## What it must prove

- A Pester test of a whole run for each label mix above: the status comment
  shows the wait and names the mix, and the next run writes nothing.
- With no status comment, or one that the coordinator cannot read, the run
  writes no status and the job still waits.
- After the owner corrects the labels and removes the wait, the job goes on.
- The user guide has a row for each reason, and the owner can do each step on
  the GitHub page of the job ticket.
- A mutation check of each new rule.
