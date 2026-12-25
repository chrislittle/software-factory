# SF-RISK-ACCEPT-SAME-SECOND-1: the owner's removal in the same second as the status counts as after it

**OPEN.** Filed 2026-12-25 by SF-CONTROL-LABEL-REMOVAL-1 (review finding). Kind: code.

> **Open board** | Open work | 100 | **SF-RISK-ACCEPT-SAME-SECOND-1** | **An owner who removes the wait label in the second before the status shows the doubt accepts a risk that nobody showed** |

## What is wrong

Design section 4, The intake step: an owner accepts a normal risk when the
owner removes `factory:needs-owner` AFTER the status comment that shows the
doubt. `Get-SfDeciderSeries` (`src/SoftwareFactory/Private/steps/DeciderAsk.ps1`)
refuses only a status that is later than the removal. When the two times are the
same, it takes the removal as the later one. The times have whole seconds.

The coordinator writes the wait label first and the status after it. An owner
who removes the label between the two writes, in the same second as the status,
accepts a doubt that the status did not show yet.

The review ran the function: it accepts two equal times. The order of the two
writes is read from the code. Nobody saw this on GitHub. The defect was there
before SF-CONTROL-LABEL-REMOVAL-1, and it is small: the window is one second.

## What it must prove

- A removal in the same second as the status accepts nothing: the job waits
  with the doubt.
- A removal one second later accepts the risk.
- The question to the decider uses the same function. Its rule for equal times
  is decided and tested also: an owner who ends a wait is not made to do it
  again with no reason that the owner can read.
- A mutation of the compare, caught.
