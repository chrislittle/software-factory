# SF-APP-TRENDS-DATA-1: the app shows the weekly trends and the time of each job

**OPEN.** Filed 2026-11-29 by SF-APP-MOCKUP-1. Kind: code.

> **Open board** | Open work | 41 | **SF-APP-TRENDS-DATA-1** | **History shows no trends and no job times: the app snapshot holds one read, not a record over time** |

## What it is

The approved mock-up has a Trends screen with four weekly charts (open
items, merged and filed, hours from start to merge, jobs sent back) and a
History table with the hours and CI minutes of each job. The app snapshot
holds the state at one time. It has no start time of a job and no record of
each week, so SF-APP-MOCKUP-1 shows those parts as "Not known yet".

The record can come from the issue timeline or the status comment history;
which one is for this item to decide. SF-APP-LIVE-2 needs the same kind of
record for its return path counts, so the two items share it.

## What it must prove

- The record has a schema, and a schema change of `app-snapshot` carries it.
- node tests drive each chart from the record; a week with no read is Not
  known, never 0.
- A chart keeps its size when the number of jobs grows (design section 11).

## Added 2026-12-31 (SF-APP-DESIGN-A-1)

- The page shows no Trends part and no time from start to merge. They could only
  say "Not known yet". This item adds them with their data, in History, Activity.
- From SF-APP-LIVE-2: the counts over time of the jobs that a reviewer or CI sent
  back, and of the items that a worker found. A node test proves that each count
  comes from the records, and that a count with no record says Not known.
