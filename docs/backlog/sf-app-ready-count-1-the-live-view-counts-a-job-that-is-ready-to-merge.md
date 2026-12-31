# SF-APP-READY-COUNT-1: the Live view and the Repository screen count a job that is ready to merge as one that waits for the owner

**OPEN.** Filed 2026-12-31 by SF-READY-TO-MERGE-1. Kind: code.

> **Open board** | Open work | 97 | **SF-APP-READY-COUNT-1** | **Your actions lists a job that is ready to merge, but the Live view filter "Waits for you" and the count on the Repository screen leave it out** |

## What it is

Since SF-READY-TO-MERGE-1, Your actions and the job panel show a job that the
guard allowed, with the merge command. Such a job has no label
`factory:needs-owner`, because the guard refuses a job with that label.

Other places of the app (`src/app/index.html`) still look only at that label:

- the filter "Waits for you" of the Live view, the order of the jobs at a
  stage, and the mark on a job in the Live view;
- the count "Waits for you now" on the Repository screen.

So the count of Your actions can be 4 while the Repository screen says 3. The
owner still finds the job in Your actions. SF-READY-TO-MERGE-1 left these
places alone, because SF-APP-ONE-JOB-1 changed the same page at that time.

The picture `docs/images/guide/your-actions.png` of the user guide is from
before the ready job in the demo too. SF-GUIDE-IMAGES-1 makes the pictures
again.

## What it does

- One function says that a job waits for the owner: the label, or a merge
  command that `ownerMergeOf` accepted or could not check. Each place above
  uses it.
- The mark in the Live view says "Ready to merge" for such a job.

## What it must prove

- A node test: with one job that has the label and one job that is ready to
  merge, Your actions, the filter and the Repository count all give 2.
- A node test: a job whose merge command is for an old commit is in none of
  them.
- A mutation for each place.
