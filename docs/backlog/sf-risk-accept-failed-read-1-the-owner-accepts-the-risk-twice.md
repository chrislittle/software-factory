# SF-RISK-ACCEPT-FAILED-READ-1: one failed read makes the owner accept the same risk again

**OPEN.** Filed 2026-12-24 by SF-INTAKE-READY-1 (review finding). Kind: code.

> **Open board** | Open work | 95 | **SF-RISK-ACCEPT-FAILED-READ-1** | **After the owner accepts a normal risk, one failed read of GitHub makes the job wait for the same answer again** |

## What is wrong

Design section 4, The intake step. The decider is not sure of the risk, and
the owner accepts a normal risk: the owner removes `factory:needs-owner`. The
coordinator finds that acceptance with the reason that the status comment
shows. When a read of GitHub fails in the next run, that run writes the
failed read as the reason. The run after it no longer finds the doubt, so the
job waits for the owner again with the risk.

It is safe: the job never goes to Ready without the owner. It is one more
action of the owner, and the status does not say why.

Two more cases have the same cause (both seen in a test run, not on GitHub):

- GitHub lists the owner's removal late. The removal starts the run, that
  run cannot say who removed the label, and it writes a failed read.
- An older removal of the label has an author that is not known. The label
  rules read only the newest event. The risk check reads each removal
  (`Get-SfOwnerLabelRemovedTime`), so it never says yes for that job. The
  owner can then set Ready by hand.

## What it must prove

- The owner accepts the risk, one or two runs fail to read, and the next good
  run moves the job to Ready with no new wait.
- The end of another wait still accepts nothing, and the end of a wait from
  before the newest answer still accepts nothing (the tests of
  SF-INTAKE-READY-1 stay green).
- A removal that GitHub lists late, and an older removal by an account that is
  not known: the owner's newest removal still accepts the risk.
- A mutation of each rule, caught.
