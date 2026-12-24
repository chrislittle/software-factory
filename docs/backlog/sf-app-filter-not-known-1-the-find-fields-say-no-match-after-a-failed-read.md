# SF-APP-FILTER-NOT-KNOWN-1: the find fields of three screens say that no job matches after a failed read

**OPEN.** Filed 2026-12-24 by SF-APP-SEARCH-NOT-KNOWN-1. Kind: code.

> **Open board** | Open work | 146 | **SF-APP-FILTER-NOT-KNOWN-1** | **The find fields of the Live view, Backlog and History say that no job matches when the app could not read the pull requests** |

## What is wrong

Found while SF-APP-SEARCH-NOT-KNOWN-1 looked for siblings of the search. The
find fields of the Live view, Backlog and History use `matchJob` in
`src/app/index.html`, as the search does. It finds a job by its title, item,
issue number or pull request number.

- When the read of the pull requests failed, the owner looks for "#52".
  Backlog says "No job ticket matches." The Live view says that the filters
  hide each job. That is an answer from no data (CLAUDE.md hard rule 13).
- The same is true for an item ID when the status of a job ticket was not
  read. The search counts those job tickets. The find fields do not.
- History says "No job ended in this read." when jobs ended and the find
  field hides all of them. That is false also when every read worked.

`searchFacts` gives the facts that the search shows. Use it here too.

## What it must prove

- A node test for each of the three screens: the read of the pull requests
  failed, and the find field has a pull request number. The screen says
  that the pull requests are Not known, with why.
- A node test: a find field that hides every job of History says that no job
  matches, not that no job ended.
- After reads that worked, each screen still says that no job matches.
- A mutation check for each case.
