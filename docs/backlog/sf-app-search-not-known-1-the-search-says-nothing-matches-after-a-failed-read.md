# SF-APP-SEARCH-NOT-KNOWN-1: the search says that nothing matches when the read of the job tickets failed

**OPEN.** Filed 2026-12-14 by SF-APP-FIRST-LOAD-1 (the review round). Kind: code.

> **Open board** | Open work | 126 | **SF-APP-SEARCH-NOT-KNOWN-1** | **The search says that no job ticket matches when the app could not read the job tickets** |

## What is wrong

Found while SF-APP-FIRST-LOAD-1 traced the listeners of the page. When the
read of the job tickets failed, the board is not known. `searchJobs` in
`src/app/index.html` then gives an empty list, and `searchHTML` says: No job
ticket or pull request matches "<text>". That is an answer from no data. It
must be Not known (CLAUDE.md hard rule 13).

SF-APP-FIRST-LOAD-1 fixed the same case while the first read runs: the
search then says that the app reads the job tickets.

## What it must prove

- A node test paints the search after a failed read. It says Not known with
  why, and it does not say that nothing matches.
- After a read that worked and found no match, the search still says that
  nothing matches.
- A mutation check for each case.
