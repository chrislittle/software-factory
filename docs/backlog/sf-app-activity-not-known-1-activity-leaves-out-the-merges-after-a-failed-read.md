# SF-APP-ACTIVITY-NOT-KNOWN-1: the Activity tab leaves out the merges when the read of the pull requests failed

**DONE 2026-12-31.** PR: feat/sf-app-design-a-1-the-app-gets-the-approved-design. Filed 2026-12-24 by SF-APP-SEARCH-NOT-KNOWN-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-ACTIVITY-NOT-KNOWN-1** | 2026-12-31. **Activity says that the merges are Not known, with why, when the app could not read the pull requests** |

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

## Done (2026-12-31)

Activity is in History now (SF-APP-DESIGN-A-1). When the read of the pull
requests failed, it says "The merges: Not known", with why, above the status
comments. "No merge" shows only after a read that worked. The test is in
`tests/js/app-console.test.js`. The mutation checks are in SF-APP-DESIGN-A-1.
