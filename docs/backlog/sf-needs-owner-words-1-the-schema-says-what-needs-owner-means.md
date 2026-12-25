# SF-NEEDS-OWNER-WORDS-1: the job-status schema says that needsOwner is true for each job with the label, and it is not

**OPEN.** Filed 2026-12-24 by SF-OWNER-WAIT-REASON-1. Kind: docs and schema.

> **Open board** | Open work | 92 | **SF-NEEDS-OWNER-WORDS-1** | **The words of the field needsOwner in the job-status schema do not match what the coordinator writes** |

## What it is

`schemas/job-status.schema.json` describes `needsOwner` as "True when the job
ticket has the factory:needs-owner label, or the step adds it." The step table
also writes false beside the label, when the reason of the wait is not found
yet (design section 5, A wait whose reason needs the guard). A failed read of
the job ticket already did that before.

One reader did trust the words: the status record in the job panel of the app
said "waits for the owner: no" for a job with the label.
SF-OWNER-WAIT-REASON-1 corrected it. The app now takes the wait from the
label, and the field only tells it that the reason is there. The next reader
of the field can make the same error.
A schema change needs a new version, and two open branches already take the
next versions, so this item waits for them.

## What it must prove

- The description says: true when the status comment shows the wait for the
  owner with its reason. The version, the sample and `docs/schema-changes.md`
  change with it, or the next version of the schema has the new words.
- A test holds the step table to the words: a status with false beside the
  label, and one with true.
