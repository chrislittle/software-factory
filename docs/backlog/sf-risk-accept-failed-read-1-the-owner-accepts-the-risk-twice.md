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

The same is true for failed reads past the limit of the read wait
(SF-READ-WAIT-TIME-1, review of 46f07441): the read wait writes its own reason
with `needsOwner` false, so `Get-SfRiskAcceptedState` finds no wait that names
the doubt (`Get-SfShownOwnerWait`).

One more case has the same cause (seen in a test run, not on GitHub): GitHub
lists the owner's removal late. The removal starts the run, that run cannot say
who removed the label, and it writes a failed read.

A third case is done. An older removal of the label by an account that is not
known made each later answer of the owner a failed read. Since
SF-CONTROL-LABEL-REMOVAL-1 the owner's own newest removal counts, whatever came
before it (`Get-SfOwnerLabelRemovedTime`). `tests/unit/Coordinator.Tests.ps1`
holds it, and also that such a removal AFTER the owner's accepts nothing.

## What it must prove

- The owner accepts the risk, one or two runs fail to read, or the reads fail
  past the limit of the read wait. The next good run moves the job to Ready with no new wait.
- The end of another wait still accepts nothing, and the end of a wait from
  before the newest answer still accepts nothing (the tests of
  SF-INTAKE-READY-1 stay green).
- A removal that GitHub lists late: the owner's removal still accepts the risk.
- A mutation of each rule, caught.
