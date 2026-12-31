# SF-APP-DESIGN-A-1: the app gets the design that the owner approved on 2026-12-31

**OPEN.** Filed 2026-12-31 by SF-APP-UX-REVIEW-1. Kind: product code.

> **Open board** | Open work | 1 | **SF-APP-DESIGN-A-1** | **TOP PRIORITY (owner, 2026-12-31): the app still has the busy main screen and 13 menu entries. The owner approved design A: a list of the jobs, and the selected job open beside it** |

## What is wrong

The owner said that the main screen is busy, messy and confusing. The owner
approved design A on 2026-12-31, after three other rounds of pictures.

## What the owner decided (2026-12-31)

- Design A: the list on the left, what is selected open on the right.
- A job opens in a simple view. One control, Show details, opens the rest. No
  part of today's job panel gets lost.
- Each name on a screen is the real name that GitHub, Claude or Azure uses, or a
  noun of the factory. The owner's example: "Standard GitHub-hosted runners",
  and not "GitHub's Linux machines".
- Not wanted: progress lines with pill markers, pictures and toy shapes, poster
  colours, a wall of technical fields.

## What to build

1. The design document first: section 11 describes the new app, its pages, and
   where each part of the old screens went.
2. Five pages: Jobs, Backlog, Releases, History and Settings. The parts of the
   old screens move into them.
3. The simple view of a job, and Show details.
4. The terms table, with its sources, as the one list of names of the app.
5. Only controls that work today: copy the merge command, the pause and its
   removal, the repository picker, the search, a new read. A setting shows its
   value and the file that holds it.

## What is not in this item

A Merge button that merges, Add a backlog item, a changed setting from the app,
and an answer to a question from the app. SF-APP-ACTIONS-1 and
SF-APP-PROPOSE-CHANGE-1 hold them. The page draws no control for them.

## What it must prove

- A table in the pull request names each fact and each control of the 13 old
  screens and of the job panel, and its place in the new app. None is missing.
- "Not known" stays an answer of its own on each page. A failed read never
  shows as an empty list, and never as "nothing waits for you".
- The page works with real data of the public sandbox, in the demo, and with a
  snapshot file. It works in dark and light, at 1440 and at 390 wide, and with
  the keyboard only.
- Each open part has a way back, and Escape does the same.
- A test holds the names: a wrong name of the terms table fails it.
- The user guide has new words and new pictures.
- The owner looks at the new app with real data before it merges.
