# SF-MERGE-COMMAND-PROGRESS-1: the merge command says that it works while it reads the proofs

**OPEN.** Filed 2026-12-30 by SF-FIRST-RUN-SANDBOX-1. Kind: code.

> **Open board** | Open work | 60 | **SF-MERGE-COMMAND-PROGRESS-1** | **The merge command prints nothing while it reads GitHub, so the owner thinks that it stopped** |

## What is wrong

`tools/Merge-SfJob.ps1` prints its lines only at the end. In the first real job
(job ticket 11 in the public sandbox, 2026-12-30), the owner asked if the
command was supposed to take a while.

## What it must prove

- The command prints one line at once, for example "The command reads the proofs
  from GitHub. This can take a minute.", and one line before the merge call.
- The lines that it gives today do not change.
- A test for the order of the lines, with a mutation check.
