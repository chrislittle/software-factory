# SF-FIRST-RUN-LIST-1: one ranked list says which items the first end-to-end run needs, and nothing else is built first

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 1). Kind: plan and docs.

> **Open board** | Stage 1: pieces | 2 | **SF-FIRST-RUN-LIST-1** | **No ranked list says which open items the first end-to-end run needs, so agents build other scope first** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1) found that no job
has gone from a job ticket to a merge on any host. The scope freeze of
design section 14.10 did not hold: 283 items are open, and agents filed 155
items after 2026-12-02 and closed 37. No list says which of the open items
the first run of SF-FLOWS-1 needs, and in which order. So each session
picks its own next item.

The owner restated the freeze on 2026-12-16: no new part starts until
SF-FLOWS-1 records one end-to-end run.

## What to do

- Read every open item. Mark each one as needed for the first run, or not.
- Keep one ranked list of the needed items in this file. The start is the
  list from finding 2 of the review, in SF-FLOWS-1:
  SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1, SF-WORKTYPE-SCRIPTS-GATE-1, SF-INTAKE-1,
  SF-DECIDER-WORKFLOW-1, SF-REVIEWER-SOURCE-MATCH-1, SF-CLOUD-REVIEWERS-1,
  SF-ACTIONS-HOST-PR-1 and SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1.
- Name the one host and the one set of work types that the first run uses
  (SF-COORDINATOR-HOST-CHOICE-1).
- Give each needed item a Stage 1 board order that matches its rank.

## What it must prove

- This file holds the ranked list, with one line for each item that says
  why the first run needs it.
- Each item on the list has a Stage 1 board line whose order matches its
  rank, and `./tools/Update-SfBoard.ps1` shows them in that order.
- Each open item not on the list says in one line why the first run does
  not need it, or the list names the reason for a group of items.
