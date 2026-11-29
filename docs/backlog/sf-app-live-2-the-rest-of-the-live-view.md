# SF-APP-LIVE-2: the Live view draws the return paths, filters and arranges by where a job runs

**OPEN.** Filed 2026-11-29 by SF-APP-1. Kind: code.

> **Open board** | Open work | 34 | **SF-APP-LIVE-2** | **The Live view's return paths have no count over time, and its filter bar does not filter the side panel** |

## What it is

Design section 11 names these parts of the Live view, which SF-APP-1 did not
build:

- the return paths drawn with counts: sent back by a review or by CI to the
  same builder, and a new item found by a worker;
- one filter bar that drives the stages and the side panel together;
- arrange by stage, or by where each job runs (its work type and place);
- lists that sort, filter and page, so hundreds of rows stay readable
  (SF-APP-1 shows the 10 newest merged and stopped jobs, and says how many
  more are on GitHub).

**What SF-APP-MOCKUP-1 built (2026-11-29).** The page now draws both return
paths above the stages, has the filter bar (work type, waits for you,
problems, sent back, risky path, a search) and arranges by stage or by where
each job runs. Its tables sort and page. What is left here:

- the counts over time: "sent back today" and "found by a worker today". The
  page shows the open jobs in round 2 or 3 as the sent back count, and
  "Found by a worker: Not known";
- the filter bar filters the stages only. The side panel (Your actions,
  Problems, Activity) does not follow it yet.

A return path count needs events over time. A snapshot holds the state at one
time, so the count needs a record of moves: the status comment history, or
the issue timeline. Which one is for this item to decide.

## What it must prove

- node tests drive each part with app-snapshot data: the counts come from the
  records, never from a guess; a count that could not be read shows Not known.
- Every part that opens has Close or Cancel, and Escape (hard rule 10).
- The words gate (`tests/js/app-words.test.js`) passes on every new screen.
