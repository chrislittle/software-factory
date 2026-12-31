# SF-APP-ONE-JOB-1: the app shows one job from its start to its merge, live, in one place

**OPEN.** Filed 2026-12-30 by SF-FIRST-RUN-SANDBOX-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 1 | **SF-APP-ONE-JOB-1** | **TOP PRIORITY (owner, 2026-12-30): the job panel now shows one job from its start to its merge, and the page reads again by itself. Left: the owner follows the next real job in the app only** |

## What is wrong

In the first real job, the owner followed the work in GitHub's issues, pull
requests and Actions pages, and in the history of the Claude scheduled tasks.
The owner said that it was not possible to follow what happened in a clean way,
and that the app must be a top priority.

The control panel (`Start-SfApp`) was not used in that job, so what it shows of
such a job is not measured yet.

## What to do first

Open the control panel on the public sandbox and compare it with job ticket 11.
Write down each question below that it does not answer. Then change the design,
show the owner a picture of the screen, and build.

The questions of the owner in that job, which one screen must answer:

- Where is the job now, and what happens next?
- Which worker runs now, since when, and where can I open its session?
- Is an extra session real work or not?
- What did the review find, and what did the builder change?
- Did the tests pass, and on which commit?
- Does something wait for me, and what do I press?

## Related items

Read them before the build, and take from each only what this screen needs:
SF-READY-TO-MERGE-1, SF-APP-NOTIFY-1, SF-APP-PAUSE-STATE-1, SF-APP-LIVE-2,
SF-APP-ACTIONS-1, SF-APP-PICKER-READ-1. The form of the app (a page, or a
desktop program) stays the owner's decision in SF-DELIVERY-ROUTE-1.

## Not verified

If a program can read the state of a cloud session from Anthropic. The page of
cloud scheduled tasks names no such call (design section 7). The claim comment
on the job ticket shows today that a session took the work.

## What it must prove

- With the data of job ticket 11, one screen answers each question above, or
  says "Not known" and why. Node tests hold this with a fixture of that job.
- The screen changes with no reload when the job moves.
- A job that waits for the owner's merge is in Your actions, with the command.
- The next real job in the sandbox: the owner follows it from start to merge in
  the app only.

## Built (2026-12-31)

PR: feat/sf-app-one-job-1-one-job-from-start-to-merge. The item stays open
until the last proof above, a real job, is done.

The owner approved a picture on 2026-12-31. The job panel has these new parts
at the top of its Overview, and the old parts stay below them:

- **The step bar:** Sort, Build, Review, CI, Merge.
- **The worker now:** which worker, since when, its session link, and what
  comes next.
- **What happened to this job:** each record of the job ticket, the end of the
  CI result and the merge, newest first, in the time of the PC.

What makes it work:

- The app snapshot is version 3: `events` for each job, `completedAt` for each
  CI result run, and `gitHubRequests`. The factory's own readers give the
  events, so a comment of a stranger is never an event.
- The claim comment of a cloud worker names the page of its session.
- The page of `Start-SfApp` reads again by itself. The wait comes from the
  count of requests. A failed read keeps the last good view, with its age.
- An owner action stops a read of the snapshot, so it does not wait behind it.

The questions of the owner, with the data of job ticket 11:

| Question | Answer on the screen |
|---|---|
| Where is the job, and what comes next? | the step bar and The worker now |
| Which worker runs, since when, where is its session? | The worker now. Job ticket 11 is from before the session line, so it shows no link |
| Is an extra session real work? | "An extra session opened. The job does not need it. It stops by itself." |
| What did the review find, and what changed? | each finding with its impact. What the builder changed is in the pull request only |
| Did the tests pass, on which commit? | the builder's `Tests:` line, and the CI result of the head commit |
| Does something wait for me? | Your action and the warn colour. The command of the merge is SF-READY-TO-MERGE-1 |

**An extra session.** `Get-SfCloudWorkerStartDecision` starts the worker for the
lowest claim only. The run of a later claim does no work for that worker, and
its session ends. It can take another start record. An extra claim of a session
that works for another worker of the job is thus not shown as extra.

**Tests.** `tests/unit/AppJobEvents.Tests.ps1` and `tests/js/app-one-job.test.js`
are new, and both use `tests/fixtures/job-events/job-11.json`. New tests are also
in AppSnapshot, AppServer, CloudWorkerStart, CopilotAgentStart and
`app-server.test.js`. A headless browser with a stand-in for Start-SfApp also
showed the new view with no reload, with the same scroll, focus and opener.

**Mutation checks.** 88 applied, 88 caught: 57 in the page and its data file, and 31 in
the module. The first run let 5 pass. Four of them got a new test. The fifth was
a check that could change nothing, so the code no longer has it.

**Review, round 2.** The reviewer said FIX FIRST, and the security pass found
nothing. What was found, and what was done:

| Finding | What was done |
|---|---|
| A finding with no impact was left out, so a SHIP with two notes said "No findings." | It makes the count Not known, and the page says so |
| Each pull request that says `Closes #<n>` counted as the job's, from anybody. A stranger could put a CI result or a merge in the history | The snapshot names the pull request of the job's own branch, by the coordinator's rule. The history, the Backlog and History tables and the merge time use only that one. On GitHub lists the others, and says that they are not the factory's |
| "Nothing waits for you." also with a status that is Not known | It is said only when the labels and the status were read. At CI it also needs the field `ownerMerge` |
| Connections and the guide told the owner to reload the page | They say that the page of `Start-SfApp` reads again by itself |
| After a first read that failed, the page never tried again | It tries again after 1 minute, then after a longer time. It opens no picker, and shows why |
| "sent it back with n findings" also counted notes | The snapshot says the part of the report for each finding. The page counts what must change, and shows the rest as notes. A report with no headings counts each item, as before |
| Two pages or two targets use twice as many requests | The design says the scope: one page of one `Start-SfApp` for one target. No part counts the whole account |
| The history was longer than the approved picture | A worker that ended has one row, its end. A worker with no end has one row, its start |

**Mutation checks of round 2.** 102 applied in the page and 31 in the module,
each one caught. The page run holds the 57 of the first run again. Two
passed at first. One got a new test. The other was a check that could change
nothing, so the code no longer has it.

**Review, round 3.** A job whose state is Not known still said "Nothing waits
for you." and promised a next step. Now each state has its own words, and one
test holds the list to the step table. With wrong labels, the page says what is
wrong and names the Problems tab. The app also said nothing about the claim of a
worker on the PC, because its comment said that the PC writes none. The PC does,
so the app now says when no session took that work yet. Mutation checks: 14
applied, 14 caught.

**Joined with SF-READY-TO-MERGE-1.** Its branch is merged into this one.

- The step bar and The worker now use its check of the merge command. A command
  for an older commit, or for a merged pull request, waits for nobody.
- That check now uses the job's own pull request. Before, it took each one that
  said `Closes #<n>`.
- `waitsForYou` is the one answer on each screen. A closed job ticket never
  waits for the owner, also not in the filter of the Backlog.
- The box with the copy button is directly below the step bar.
- After the merge, The worker now says that the pull request merged.
- The demo shows one job that is ready to merge, with its history.

Mutation checks of the join: 19 applied, 19 caught. One
passed at first, and got a test. A headless browser showed
the panel of a ready job at 1300 pixels.

**Review of the join.** The stage pill read the label itself, so it did not say
the same as the step bar. It now asks `waitsForYou`. A search of each reader found
four more places, and each one now asks it too:

- The step bar said that Merge was done for an open job at Merged that waits.
- Where said nothing about the wait of a job at Building.
- The Live view by place and the count on Trends left out an open job at Merged
  or Stopped that waits.

One test asks 13 places of the page for each state, open and closed. Mutation
checks: 11 applied, 11 caught.

**Not measured.** The session line in a real cloud session. A read of a real
target by the page itself, and its count of requests.

**Left, each in its own item:** SF-APP-UX-REVIEW-1 (the whole UX),
SF-APP-CI-HISTORY-1 (the CI result of an older commit). SF-APP-NOTIFY-1,
SF-APP-LIVE-2, SF-APP-ACTIONS-1, SF-APP-PICKER-READ-1, SF-APP-READ-GROWTH-1 and
SF-APP-PAUSE-STATE-1 stay open: this item finishes none of them.
