# SF-APP-BACKLOG-DATA-1: the Backlog screen shows the item files that have no job ticket yet

**OPEN.** Filed 2026-11-29 by SF-APP-MOCKUP-1. Kind: code.

> **Open board** | Open work | 43 | **SF-APP-BACKLOG-DATA-1** | **The Backlog screen shows job tickets only: the item files with no job ticket are Not known yet** |

## What it is

The approved mock-up's Backlog screen lists each OPEN item file of
`docs/backlog/`: the items to approve, the ready ones, the ones in a job,
and the ones not for the factory, with the proposed version and priority of
each. The app snapshot holds the job tickets only. SF-APP-MOCKUP-1 shows
the job tickets by state, and says that the item files with no job ticket
are "Not known yet".

The approval of an item and the change of its version or priority are owner
actions (SF-APP-ACTIONS-1). This item is the read only.

## What it must prove

- A schema change of `app-snapshot` carries the item files of the target's
  backlog folder, read in `src/SoftwareFactory/Private/external/`.
- node tests drive the tabs with the new sample, and the counts come from
  the item files; a read that failed is Not known.
