# SF-DONE-MEANS-INTAKE-1: no step asks the decider what "done" means, so every start record says Not known

**OPEN.** Filed 2026-12-04 by SF-DONE-MEANS-1. Kind: code and a sandbox run. The exception to the scope freeze (design section 14.10) names SF-DONE-MEANS-1 and does not name this item. So this item waits for the freeze to end, unless the owner adds it to the exception.

> **Open board** | Stage 1: pieces | 23 | **SF-DONE-MEANS-INTAKE-1** | **No step at intake asks the decider what "done" means, so each worker gets "Not known" and checks against the item file only** |

## What is wrong

Design section 4, What "done" means. SF-DONE-MEANS-1 built the place for the
sentences (the field `doneMeans` of the status comment), the rules for them,
and the start record that gives them to each worker. It did not build the
step that asks the decider. No decider runs yet (SF-DECIDER-1), and no
intake makes a job ticket (SF-INTAKE-1).

So today the field of every job has the answer `none`. Every start record
says `What "done" means: Not known. No decider wrote the sentences.`

## What to build

- At intake, the coordinator asks the decider for the step What "done"
  means (design section 6). The decider answers "written" with two or three
  sentences, or "not sure".
- The answer comes back through GitHub, from the decider's trusted source
  only (SF-DECIDER-1 says how).
- The step gives the answer to `Set-SfStatusDoneMeans`, and writes the
  status comment that it returns. That function stores the first answer
  only.
- If `NeedsOwner` is true, the step adds the label `factory:needs-owner`.
  The function gives `NeedsOwner` true again on a later run for a stored
  "not sure" answer. So a run that stopped between the status write and the
  label adds the label on the next run.
- A job ticket at the state To sort has no status comment today. This step
  writes the first one.
- The step holds the lock of the job while it reads and writes the status
  comment (design section 5). The step table and the merge command copy the
  field from the status comment that they read. A write with no lock can
  come between that read and that write, and the sentences are then lost.
- A job with the answer "not sure" does not go to Ready before the owner
  chooses the sentences (SF-DONE-MEANS-OWNER-1).
- A sentence can hold `@name`. The status comment and each start record show
  the sentence, so GitHub can send a notice to that account. The step
  refuses a sentence with `@`, or writes it so that GitHub sends no notice.
  The security pass of SF-DONE-MEANS-1 found this (2026-12-04).

## What it must prove

- A Pester test: intake with a decider answer "written" writes one status
  comment with exactly the sentences of the decider. A second run writes
  nothing.
- A kill-resume test (CLAUDE.md hard rule 3): stop the step before the
  status write, after it, and after the label. Run it again each time. The
  job ends with one status comment, one answer and, for "not sure", the
  label.
- A Pester test: an answer from an account that is not the decider's
  trusted source is not used.
- A Pester test: a coordinator run for the same job at the same time does
  not write over the sentences. The step waits for the lock, or does
  nothing.
- A Pester test: a failed read of the answer is Not known. The step stores
  nothing, and the job waits (CLAUDE.md hard rule 13).
- A Pester test: a decider sentence with `@name` sends no notice. The step
  refuses it, or writes it in a form that GitHub does not read as a mention.
- A mutation check on each rule.
- One run in `factory-sandbox`: a job ticket shows its sentences, the start
  record of the reviewer holds them, and the review report names them. This
  is the sandbox run that SF-DONE-MEANS-1 left open.
