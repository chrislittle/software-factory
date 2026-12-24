# SF-APP-ACTIVITY-NOT-KNOWN-1: the Activity tab leaves out the merges when the read of the pull requests failed

**OPEN.** Filed 2026-12-24 by SF-APP-SEARCH-NOT-KNOWN-1. Kind: code.

> **Open board** | Open work | 147 | **SF-APP-ACTIVITY-NOT-KNOWN-1** | **The Activity tab shows no merge, and does not say why, when the app could not read the pull requests** |

## What is wrong

Found while SF-APP-SEARCH-NOT-KNOWN-1 looked for siblings of the search.
`activityOf` in `src/app/index.html` takes the merges from the pull requests.
When that read failed, it gives the status comments only. `dockBody` asks only
if the job tickets were read. So the tab shows a list with no merge, or "The
app read no status comment and no merge." It does not say that the merges are
Not known (CLAUDE.md hard rule 13). The Problems tab names the failed read.

## What it must prove

- A node test paints Activity after the read of the pull requests failed. It
  shows the status comments, and it says that the merges are Not known, with
  why.
- After reads that worked and found no merge, it says so with no Not known.
- A mutation check for each case.
