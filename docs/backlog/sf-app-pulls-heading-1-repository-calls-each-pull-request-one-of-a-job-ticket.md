# SF-APP-PULLS-HEADING-1: Repository calls each pull request one of a job ticket when the job tickets were not read

**DONE 2026-12-31.** PR: feat/sf-app-design-a-1-the-app-gets-the-approved-design. Filed 2026-12-24 by SF-APP-SEARCH-NOT-KNOWN-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-PULLS-HEADING-1** | 2026-12-31. **Repository says that the job tickets of the pull requests are Not known when the app could not read them** |

## What is wrong

Found while SF-APP-SEARCH-NOT-KNOWN-1 traced the pull requests of the
snapshot. `ConvertTo-SfAppSnapshotEntry` keeps the pull requests that close a
job ticket. When the read of the issues failed, it cannot know the job
tickets, so it keeps each pull request that closes any issue. The Repository
screen still says "Open pull requests of job tickets" with a count. Which of
them belong to a job ticket is Not known (CLAUDE.md hard rule 13).

## What it must prove

- A node test paints Repository after the read of the job tickets failed. It
  shows the pull requests, and it says that their job tickets are Not known,
  with why.
- After reads that worked, the heading and the count stay as they are.
- A mutation check for each case.

## Done (2026-12-31)

Repository is in Settings now (SF-APP-DESIGN-A-1). When the job tickets were not
read, the heading says "Open pull requests", and the page says "Their job
tickets: Not known", with why. The test is in `tests/js/app-console.test.js`.
The mutation checks are in SF-APP-DESIGN-A-1.
