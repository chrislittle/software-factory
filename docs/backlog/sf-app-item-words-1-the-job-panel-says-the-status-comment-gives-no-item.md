# SF-APP-ITEM-WORDS-1: the job panel says that the status comment gives no item ID when the comment was not read

**OPEN.** Filed 2026-12-24 by SF-APP-SEARCH-NOT-KNOWN-1. Kind: code.

> **Open board** | Open work | 148 | **SF-APP-ITEM-WORDS-1** | **The job panel says that the status comment gives no item ID when the app could not read that comment** |

## What is wrong

Found while SF-APP-SEARCH-NOT-KNOWN-1 looked for siblings of the search. The
Backlog file tab of the job panel (`jobDrawerBody` in `src/app/index.html`)
says "The status comment gives no item ID." for every job with no item. It
says so also when the status comment was not read, was refused, or is not
there. Only a comment that was read can give no item ID (CLAUDE.md hard
rule 13).

## What it must prove

- A node test paints the tab for a job whose status is Not known. It says why
  the status is Not known, and it says nothing about what the comment gives.
- A job with no status comment says that it has none.
- A mutation check for each case.
