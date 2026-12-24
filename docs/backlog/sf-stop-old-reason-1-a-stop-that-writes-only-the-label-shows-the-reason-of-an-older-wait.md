# SF-STOP-OLD-REASON-1: a stop that writes only the owner label can show the reason of an older wait

**OPEN.** Filed 2026-12-24 by SF-RUN-JOB-ISOLATION-1. Kind: code.

> **Open board** | Open work | 99 | **SF-STOP-OLD-REASON-1** | **When a stop writes only the owner label, the owner can read the reason of an older wait** |

## What it is

Found by a trace of the code in SF-RUN-JOB-ISOLATION-1; no run showed it.

1. A job waits for the owner, and the status comment holds that reason with
   `needsOwner` true.
2. The owner removes `factory:needs-owner`.
3. The next run stops the job before it writes a new status comment, and only
   the label is written. This happens when the status write fails after the
   label write, or when the stop throws (design section 5, One job that
   throws).
4. The label is there and the status comment still shows the old wait. The
   step table reads that as "the wait is shown" and writes nothing
   (`Get-SfNextStep`). The app shows the old reason
   (`actionsOf` in `src/app/index.html`).

So the owner reads a reason that is not the cause of this wait. The job
state is right, and no worker starts.

A second case, from the review of SF-RUN-JOB-ISOLATION-1: the status comment
shows no wait (`needsOwner` false), and the stop writes only the label. The
app then says "The job waits for the owner. The status comment gives no
reason." That is true, but the owner does not read that the stop failed.

## What it must prove

- A Pester test: a status comment that shows an older wait, the owner removes
  the label, and then a stop that writes only the label. After the next run
  that can write, the status comment does not hold the old reason.
- The same test with a status comment that shows no wait: the owner reads why
  the job waits, or that the reason is Not known.
- A kill-resume test for the stop between the label and the status comment,
  with an older wait in the status comment (hard rule 3).
- A mutation that drops the fix makes those tests fail.
