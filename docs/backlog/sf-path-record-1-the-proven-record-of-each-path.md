# SF-PATH-RECORD-1: nothing measures how well each path builds, so routing cannot prefer the path with the better record

**OPEN.** Filed 2026-12-04 by SF-QUEUE-AGENT-1. Kind: design, schema and code. Waits for SF-FLOWS-1 and SF-ROUTE-PATHS-1, and for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 109 | **SF-PATH-RECORD-1** | **The factory does not measure how many jobs of the Claude path and of the GitHub Copilot path merge in round 1** |

## What is wrong

Design section 7, The Claude path and the GitHub Copilot path, rule 4
(added by SF-QUEUE-AGENT-1). For a hard job, the path with the better
proven record gets the job. The design gives a first definition:

- the record of a path is the share of its jobs in this target that merged
  in round 1;
- it counts the last 20 finished jobs of that path with the same difficulty;
- a path with fewer than 5 such jobs has no record;
- a path wins when its record is higher by 10 points or more.

No code reads a record. The three values (20, 5 and 10) come from no
measurement: they are a first proposal. No job has gone from item file to
merge yet (SF-FLOWS-1), so no data exists to test them.

## What to build

- Find first what a finished job ticket holds on GitHub: its work type
  label, its round, its state and the labels of its job facts. The
  coordinator steps no closed job today, and reads one only to remove its
  start labels and `ready-to-merge` (design sections 7 and 11). Write
  into the design how the record is read, and what a job that stopped or
  that the owner closed counts as.
- One pure function that gives the record of each path from a list of
  finished job tickets, or "no record", or Not known.
- The boundary read of the finished job tickets, with every page followed.
- The three values as settings with defaults. The schema change has a
  `schemaVersion` bump, samples and an entry in `docs/schema-changes.md`.
- The app shows the record of each path, with the count of jobs behind it.

## What it must prove

- A Pester test with job tickets that can disagree: two paths with other
  shares, other difficulties and other ages. The record counts only the
  same difficulty and only the newest jobs up to the limit.
- Exactly 4 jobs give "no record", and exactly 5 give a record. A lead of
  exactly 9 points does not decide, and a lead of exactly 10 points does.
- A failed read, or a page that was not followed, is Not known. It is
  never "no record" and never a record of 0.
- A mutation check for each rule and each boundary value.
- After SF-FLOWS-1 has real jobs in `factory-sandbox`: the record of each
  path is read from them, and the result is written here. If the three
  values do not fit that data, the design changes first.
- The owner sees the definition in plain words and confirms it, or changes
  it (design section 12).
