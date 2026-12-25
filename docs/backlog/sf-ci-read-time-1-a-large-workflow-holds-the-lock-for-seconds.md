# SF-CI-READ-TIME-1: a large CI workflow inside the size limits takes 6 to 13 seconds to read

**OPEN.** Filed 2026-12-24 by SF-CI-RESULT-STEP-1, from the security pass on SF-CI-CONTINUE-ON-ERROR-1. Kind: code.

> **Open board** | Open work | 40 | **SF-CI-READ-TIME-1** | **A large CI workflow can hold the coordinator's lock for 6 to 13 seconds while the factory reads it** |

## What it is

The factory reads the CI workflow at the head commit for the merge proof. A
builder's branch can write that file. The coordinator holds its lock during
the read.

`Read-SfWorkflowJobs` (`Private/bootstrap/CiWorkflow.ps1:129`, with its reason
from line 127) refuses a text of more than 200000 characters as Not known. The next lines refuse a line of more than 20000
characters. A text inside both limits is read whole.

The security pass on SF-CI-CONTINUE-ON-ERROR-1 (commit `7e59a72e`) measured
texts of 139,000 to 162,000 characters. Each took 6 to 13 seconds. The
measurement is of that commit. SF-CI-RESULT-STEP-1 changed how the job is
read, and nobody measured the time again.

The impact is Low. The read always ends with an answer, and nothing merges
because of it. Other jobs wait for the lock during that time.

Two options:

- a lower limit on the size of the text;
- a faster read.

A lower limit must still accept the CI workflow of the factory and of each
target that the factory works on.

## What it must prove

- The measurement again, on the code of that day: the slowest text shapes
  inside the limits, with their size and time. Include many jobs, many
  aliases and a long text in quotes.
- A test with the slowest of these texts. The read gives its answer inside a
  limit in seconds that the item sets, with the reason for that limit.
- A text over a changed limit is Not known, and the guard refuses the merge.
  A text at the limit is read.
- Each real workflow that the tests read gives the same answer as before.
- A mutation check of each changed limit: with the old limit back, a test
  fails.
