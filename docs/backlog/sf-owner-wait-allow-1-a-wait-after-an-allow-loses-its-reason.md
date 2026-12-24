# SF-OWNER-WAIT-ALLOW-1: a run stopped before the status write loses the reason of a wait that is not a refusal of the guard

**OPEN.** Filed 2026-12-24 by SF-OWNER-WAIT-REASON-1. Kind: code.

> **Open board** | Open work | 92 | **SF-OWNER-WAIT-ALLOW-1** | **After a stop at the guard step, two kinds of owner wait still show "The job waits for the owner." and not their reason** |

## What it is

SF-OWNER-WAIT-REASON-1 makes the next run ask the guard again when a run
stopped between `factory:needs-owner` and the status comment. That gives back
the reason of a refusal. Two kinds of wait at the same place are not the
guard's refusal, and their reason is still lost:

1. **A wait after an allow.** The settings name the coordinator for the merge
   call (`mergeCall` `coordinator-routine`), or do not say who makes it. The
   first run had an allow. The next run cannot get one, because the guard
   refuses each job with the label. The step table must not make up an allow
   (CLAUDE.md hard rule 12).
2. **A missing script after a failed test record.** The test record sends the
   job back to the builder, and a script of the builder is missing. The step
   table asks the guard, and then asks for the scripts. The scripts step drops
   the guard's decision (SF-GUARD-SCRIPTS-LOOP-1), so the step table does not
   ask for the scripts here (`Get-SfNextStep`, the branch of a job that waits).
   Do this part after SF-GUARD-SCRIPTS-LOOP-1.

The job state, the labels and the workers are right. Only the reason is lost.

## What it must prove

- A kill-resume test with `mergeCall` `coordinator-routine`: a stop between
  the label and the status write ends with the reason that tells the owner to
  change `mergeCall`. The words do not say that the guard allows the merge
  when no answer of the guard in that run said it.
- A kill-resume test with a `FAILS ON HEAD` test record and a missing script
  of the builder: the same stop ends with the reason of the scripts check.
- No merge call, no dispatch and no worker start in either test.
- A mutation that drops each fix makes its test fail.
