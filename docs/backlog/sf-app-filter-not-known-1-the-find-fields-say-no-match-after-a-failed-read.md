# SF-APP-FILTER-NOT-KNOWN-1: the find fields of three screens say that no job matches after a failed read

**DONE 2026-12-31.** PR: feat/sf-app-design-a-1-the-app-gets-the-approved-design. Filed 2026-12-24 by SF-APP-SEARCH-NOT-KNOWN-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-FILTER-NOT-KNOWN-1** | 2026-12-31. **The three find fields are one search now, and it says which read is Not known** |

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

## Done (2026-12-31)

SF-APP-DESIGN-A-1 took the three find fields away. Jobs, Backlog and History
have one field, Find a job, and it is the search. It takes the place of the
list, so no page can say that no job ended because a filter hides the jobs. It
uses `searchFacts`, so it says which read is Not known, with why.
`tests/js/app-first-load.test.js` holds each case: the read of the job tickets
failed, the read of the pull requests failed, both failed, and both worked.
