# SF-OWNER-WAIT-ALLOW-1: a run stopped before the status write loses the reason of some waits at the guard step

**OPEN.** Filed 2026-12-24 by SF-OWNER-WAIT-REASON-1. Kind: code.

> **Open board** | Open work | 92 | **SF-OWNER-WAIT-ALLOW-1** | **After a stop at the guard step, some owner waits still lose their first reason** |

## What it is

SF-OWNER-WAIT-REASON-1 makes the next run ask the guard again when a run
stopped between `factory:needs-owner` and the status comment. That gives back
the reason of a refusal. These waits at the same place still lose it:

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
3. **Another settled answer comes first.** The run after the stop writes
   `needsOwner` true with the first answer that waits for the owner, or that
   no later run changes by itself (design section 5, A wait whose reason needs
   the guard). If that answer is about that one run only, the first reason is
   lost. The known cases: the guard could not read a check in that run; the
   coordinator could not ask the guard; CI failed in a new run on the same
   commit, and passes later; the guard refuses only for the pause, a release
   stop or a later version, and another refusal comes back after it. The words
   are true for that run.
4. **Another account removes the label, and CI runs again.** The run after the
   stop finds the label removed by an account that is not an owner, and the
   answer without the label is a wait that a later run can change. The run
   writes the notice of the removal with `needsOwner` true, and no reason. The
   same is true when that run could not ask the guard: the status comment then
   says only that.

The job state, the labels and the workers are right. Only the reason is lost.

## What it must prove

- A kill-resume test with `mergeCall` `coordinator-routine`: a stop between
  the label and the status write ends with the reason that tells the owner to
  change `mergeCall`. The words do not say that the guard allows the merge
  when no answer of the guard in that run said it.
- A kill-resume test with a `FAILS ON HEAD` test record and a missing script
  of the builder: the same stop ends with the reason of the scripts check.
- For each case of parts 3 and 4: a test that ends with the first reason, or a
  decision in `docs/design.md` that the later answer is good enough.
- No merge call, no dispatch and no worker start in any test.
- A mutation that drops each fix makes its test fail.
