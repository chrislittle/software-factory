# SF-APP-BACKLOG-DATA-1: the Backlog screen shows the item files that have no job ticket yet

**OPEN.** Filed 2026-11-29 by SF-APP-MOCKUP-1. Kind: code.

> **Open board** | Open work | 43 | **SF-APP-BACKLOG-DATA-1** | **The page Backlog shows job tickets only: the app does not read the item files** |

## What it is

The approved mock-up's Backlog screen lists each OPEN item file of
`docs/backlog/`: the items to approve, the ready ones, the ones in a job,
and the ones not for the factory, with the proposed version and priority of
each. The app snapshot holds the job tickets only. SF-APP-MOCKUP-1 shows
the job tickets by state, and says that the item files with no job ticket
are "Not known yet".

The approval of an item and the change of its version or priority are owner
actions (SF-APP-ACTIONS-1). This item is the read only.

The part Item file in the details of a job has the same gap: it shows the item ID from
the status comment, and the item file itself as "Not known yet". The same
read fills it: the file name, its link on GitHub, its status line and its
version line.

## What it must prove

- A schema change of `app-snapshot` carries the item files of the target's
  backlog folder, read in `src/SoftwareFactory/Private/external/`.
- node tests drive the tabs with the new sample, and the counts come from
  the item files; a read that failed is Not known.

## Added 2026-12-31 (SF-APP-DESIGN-A-1)

Backlog says in one sentence that the app does not read the item files yet. The
details of a job have no part Item file: the owner removed it. The item ID is at
the top of the job.
