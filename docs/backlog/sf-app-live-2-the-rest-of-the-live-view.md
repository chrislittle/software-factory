# SF-APP-LIVE-2: the Live view draws the return paths, filters and arranges by where a job runs

**OPEN.** Filed 2026-11-29 by SF-APP-1. Kind: code.

> **Open board** | Open work | 34 | **SF-APP-LIVE-2** | **The Live view has no return paths, no filter bar and no arrange by where it runs** |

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

A return path count needs events over time. A snapshot holds the state at one
time, so the count needs a record of moves: the status comment history, or
the issue timeline. Which one is for this item to decide.

## What it must prove

- node tests drive each part with app-snapshot data: the counts come from the
  records, never from a guess; a count that could not be read shows Not known.
- Every part that opens has Close or Cancel, and Escape (hard rule 10).
- The words gate (`tests/js/app-words.test.js`) passes on every new screen.
