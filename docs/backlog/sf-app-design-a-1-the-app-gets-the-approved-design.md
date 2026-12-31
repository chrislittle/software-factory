# SF-APP-DESIGN-A-1: the app gets the design that the owner approved on 2026-12-31

**DONE 2026-12-31.** PR: feat/sf-app-design-a-1-the-app-gets-the-approved-design. Filed 2026-12-31 by SF-APP-UX-REVIEW-1. Kind: product code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-DESIGN-A-1** | 2026-12-31. **The app has the approved design: five pages, one job as a simple view with its details one step away, and the real names** |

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

## Where each part went

The table names each fact and each control of the 13 old screens, of the status
bar and of the job panel. "Details" is what Show details opens. "Not shown" means
that the old part could only say "Not known yet": its open item adds it.

| Old place | Fact or control | New place |
|---|---|---|
| Status bar | Repository, and the button that chooses one | Its name in the top bar, on each page. A button only for a file with two or more repositories. The facts in Settings, Repository |
| Status bar | Released version, version in work | Releases, the version in work. The released version is not shown (SF-APP-VERSIONS-DATA-1) |
| Status bar | Pause: On, Off or Not known, with its time | Foot of the list, when it is On or Not known; Settings, Pause. While it is On, a band under the top bar |
| Status bar | Button Pause | The button in the top bar; Settings, Pause; the band has Remove the pause |
| Status bar | Coordinator, last write | Settings, Connections |
| Status bar | Count of problems | Jobs, group Problems |
| Status bar | Count of Your actions | The count beside Jobs in the top bar, on each page; Jobs, group Your actions |
| Status bar | CI result of main | Not shown (SF-APP-REPO-DATA-1) |
| Status bar | Count of reads that are Not known | Settings, Connections, in its row and in its table; each one is in Problems too |
| Status bar | Source, time of the read | The time: foot of the list, on each page. The source: gone, the owner's decision. Settings, Connections says what gave the data |
| Status bar | A failed newest read, with why | A band under the top bar, on each page |
| Status bar | Search over all job tickets and pull requests | The field Find a job, on Jobs, Backlog and History |
| Navigation | 13 entries, count of open jobs | Five entries; Jobs has a count for each group; History, Activity has the count of open job tickets |
| Live view | Each job at its stage | Jobs, by group; the job view shows its step |
| Live view | Jobs at To sort | Backlog, To sort; a line in Jobs gives the count |
| Live view | A station for each builder with its jobs | The second line of the job's row; Settings, Work types, Open jobs now |
| Live view | Builder slots and limits | Settings, Work types, the opened work type |
| Live view | Waits for you | Jobs, Your actions |
| Live view | Merged, 10 newest | Jobs, the merged jobs of the newest day that has one; History for all |
| Live view | Stopped, closed | History |
| Live view | Not known column, with why | Jobs, Not known; the job view says why |
| Live view | Return path "sent back", its count | Each job says its round; What happened has each FIX FIRST. The count over all jobs is gone |
| Live view | Return path "found by a worker" (always Not known) | Gone: no data |
| Live view | Design stage (always empty) | Gone: the step table has no such state |
| Live view | Filters: waits for you, problems | The groups of Jobs |
| Live view | Filters: builder, risky paths, round 2 or 3 | Find a job: write the builder, "risky path" or "round 2" |
| Live view | Filter: version (always Not known yet) | Gone: no data |
| Live view | Arrange by where it runs | Gone as a view; Settings, Work types says where each work type runs, and its open jobs |
| Live view | Side panel, Your actions with the reason | Jobs, Your actions; the job view |
| Live view | Side panel, Problems with Open job and the GitHub link | Jobs, Problems, one row for each |
| Live view | Side panel, Activity | History, Activity |
| Backlog | Job tickets at To sort and Ready | Backlog |
| Backlog | Tabs In a job, Closed, Not known, All | Jobs; History; Jobs, Not known; Find a job looks in all |
| Backlog | Stage, round, work type, pull request of each | The job view: the step boxes, Details, On GitHub |
| Backlog | Item files with no job ticket: Not known yet | Foot note of Backlog |
| Backlog, History | Sort by a column, pages of 25, 50 or 100 | Fixed order, newest first; Show more. The sort by a column is gone |
| Versions | Released, in work, planned | Releases, in work. The others are not shown (SF-APP-VERSIONS-DATA-1) |
| Releases | Steps 1 to 5, Not known yet | Not shown (SF-APP-VERSIONS-DATA-1) |
| Releases | Release workflow, later steps, who starts each one, its repository | Releases, The steps of a release |
| Releases | Release button, always disabled | Gone: the text says to run the workflow on GitHub |
| Releases | Release history, Not known yet | Not shown (SF-APP-VERSIONS-DATA-1) |
| Repository | Repository, public repository | Settings, Repository; Releases |
| Repository | main, Not known yet | Not shown (SF-APP-REPO-DATA-1) |
| Repository | Open pull requests: number, title, draft, closes, CI result runs, mergeable | Settings, Repository. Mergeable is not shown (SF-APP-REPO-DATA-1) |
| Repository | Branches and worktrees, Not known yet | Not shown (SF-APP-REPO-DATA-1) |
| History | Ended jobs, result, merge time, last labels | History, by day; the job view |
| History | Counts: ended, merged, stopped, closed | History, Activity |
| History | Time from start to merge, Not known yet | Not shown (SF-APP-TRENDS-DATA-1). The time of each worker is in What happened |
| Trends | Four counts of now | History, Activity |
| Trends | Four empty charts | Not shown (SF-APP-TRENDS-DATA-1) |
| Work types | Name, product, model, where it runs, CI runners, open jobs, limit, state, proof | Settings, Work types; the rest in the opened work type |
| Work type panel | Each field of the registry | Settings, Work types, the opened work type |
| Routing rules | Order, what a builder can take, state, why routing skips it | Settings, Rules |
| Routing rules | Complexity: definition, where a builder may run, "Not set" | Settings, Rules |
| Routing rules | Risky paths: the factory's own, security pass, layer-2 scan | Settings, Safety |
| Version rules | Four limits for a patch and a minor version | Settings, Rules |
| Compute | Places, work types, open jobs, limits | Settings, Work types |
| Compute | CI runners; machines, Not known yet | Settings, CI runners. The machines are not shown (SF-APP-CONNECTIONS-DATA-1) |
| Connections | What gave the data, five reads with time and reason, coordinator, counts | Settings, Connections |
| Connections | How the page reads again; sign-ins, Not known yet | Settings, Connections. The sign-ins, tokens and tools are not shown (SF-APP-CONNECTIONS-DATA-1) |
| Settings | The pause and its button | Settings, Pause |
| Settings | Merge: who merges, merge call | Settings, Merge |
| Settings | Owners, trusted sources, control issue, gaming check, test record | Settings, Safety |
| Settings | Lock issue, Azure region of the coordinator | Settings, Connections |
| Settings | Version in work, release workflow, later steps | Releases |
| Settings | Builder slots kept for later versions | Settings, Rules |
| Settings | CI runners | Settings, CI runners |
| Settings | Paid tests, spend limits | Settings, Spend limits |
| Settings | Field name of each value | Gone, the owner's decision |
| Settings | "Not used by the factory yet" | Beside each value, also in the simple view |
| Settings | The file, and how to change a value | The last line of each part |
| Job panel | Title, state, item ID, job number | The top of the job view |
| Job panel | Five steps | The five boxes |
| Job panel | Your action, reason, copy of the merge command | The job view |
| Job panel | The worker now, session link, what comes next | The job view |
| Job panel | What happened, with findings, tests, models, session links | The job view: one line each, a click opens it |
| Job panel | Status Not known, failed reads, labels and status that disagree | What is wrong, in the job view |
| Job panel | Closed, with its last labels | The job view |
| Job panel | Stage, where, round, builder, models, CI runners, item, risky path, reason | Details, for the round, builder, reviewer, models, CI runners and risky path. The item is at the top. Stage and where: gone. The reason shows when the job waits or stopped |
| Job panel | Fields of the registry behind them | Gone, the owner's decision |
| Job panel | Four checks before the merge | The answers in the step boxes; the security pass in Details; the commit and the link in the opened line of What happened |
| Job panel | Job ticket, label count, pull request, draft, CI result runs, other pull requests | Details, On GitHub: the job ticket, the pull requests and one CI workflow run. The label count: gone |
| Job panel | Tab GitHub issue: labels, status comment with time and link, last change | Gone, the owner's decision: the link opens the job ticket. What is wrong still says when the two do not agree |
| Job panel | Tab Backlog file: item ID, where it comes from, Not known yet | The item ID at the top of the job view. The file is not shown (SF-APP-BACKLOG-DATA-1) |
| Each | Close, Cancel, Escape, the notice of the demo, the message | The same |

## Done (2026-12-31)

**What changed.** The 13 screens and the job panel are five pages now: Jobs,
Backlog, Releases, History and Settings with ten parts. A job opens as a simple
view, and Show details holds the rest. The inventory above gives the new place of
each fact and control. The reads, the rule for "waits for you", the event words
and the escaping are the same functions as before. The old screens and their code
are gone. `docs/app-names.md` is the one list of names. Design section 11, the
user guide and its 20 pictures follow the pages. The catalogue, the registry
samples and the bootstrap messages have the product names of today. The
owner-words skill has the nouns of the new pages.

**What the old app had and this one does not have.** Sort by a column, the pages
of a long list, the arrangement by place, the count of return paths over all
jobs, and the filter lists. One search takes the place of the filters. The empty
version filter, the empty design stage and the empty charts of Trends are gone.

**Closed here too.** SF-APP-ACTIVITY-NOT-KNOWN-1, SF-APP-PULLS-HEADING-1,
SF-APP-ITEM-WORDS-1, SF-APP-FILTER-NOT-KNOWN-1, SF-APP-LIVE-2 and
SF-APP-SAVED-VIEWS-1. What is left of SF-APP-LIVE-2 is in SF-APP-TRENDS-DATA-1.

**Tests.** `tests/js/app-names.test.js` holds the names, and
`tests/js/app-pages.test.js` holds how each part opens and closes. The other
node tests of the app follow the five pages. The builder did not run the full
suite.

**Mutation checks.** 77 applied, 76 caught: 33 of 34 in the build, and 43 of 43
in the fix round. The one that is not caught broke a flag that no code read, so
the flag was removed. Two others had no test at first: a read that moved the
focus in an open dialog, and a first read that stopped with an error. Each has a
test now that catches it.

**Looked at.** The demo at 1440 and 390 pixels wide, dark and light, and with the
keyboard only. A live read of the public sandbox through `Start-SfApp`, dark:
it has one merged job and no open job.

**Not proven.** The Jobs page with an open job of a real target, and a pause of a
real target from the new dialog. The snapshot file has node tests only. The owner
looks at the app with real data before the merge (SF-APP-UX-REVIEW-1). A target
that was installed before keeps the old product names in its own registry file,
for example "GitHub Copilot coding agent". The app shows the names of that file.
The update of the target brings the new names.

## The fix round (2026-12-31)

The independent review said FIX FIRST. The coordinating session also read the
public sandbox, where nothing ran. Each finding has a test.

| Finding | What changed |
|---|---|
| "Ready to merge: Not known" also said "Do this on GitHub" | It says not to merge on GitHub, because no guard checks that merge, and it has Read again. A snapshot file says to reload the page |
| Settings, Rules lost "Where a builder may run" and the rule of the complexity | Both are back |
| "It closes job N" did not open the job | It opens the job. A job that the read does not hold is text |
| No test held the reset of the selection after another repository | A test with job 109 in two repositories |
| Four sentences beside values said more than the code does | They say what the settings file names |
| `#settings/12` stopped the page | A number is a job only on Jobs, Backlog and History |
| "Slots in use" was Not known for a limit above 8 | It gives the known count |
| The old jobs stayed on the page while another repository was read | The page says at once that it reads. An error in that read, and an answer for an older choice, have their rules too |
| Jobs was almost empty when nothing ran | It shows the merged jobs of the newest day, and the newest one is open. With no job, it says how a job starts |
| "Each read passed" beside a pause that nobody read | "5 reads passed, pause not read". The pause says "Not read yet", or "Not read after the last action" |
| The comment about the font, and the Problems row of the guide, were old | Both are right now. SF-APP-FONTS-1 names Source Sans 3 |

The review-traps skill has the two new kinds: one sentence for two states, and a
table that loses its column headings.

## The look, and what the owner removed (2026-12-31)

The owner looked at the built app with real data, and said:

- "the color is nothing like I approved. is there a light & dark or something",
  then "just make it an option like all apps. light, dark or match a persons pc".
- "this is very messy." about the details of a job.
- "the work types tab has show details / hide details but nothing changes".
- "also what is this source? I don't get it. and yes that detail is much cleaner",
  about the repository dialog and about the new picture of the job details.

**Appearance.** Settings has a tenth part with Light, Dark and Match this PC. The
app starts in Dark, the approved look. The choice is in the cookie `sf-theme`,
because `Start-SfApp` takes a new port at each start and other storage is kept
apart by port. The cookie holds that word only.

**Show details is only on a job.** Settings and Releases have no such control. A
node test compares each page with its details and without them, so a control that
changes nothing fails. A long list has its own Show all.

**The details of a job.** The owner approved the picture, and with it these
removals. Each is the owner's decision: Stage, Where, the second Item, Reason for
a job with no problem, Item file, the labels, the copy of the status comment, the
paragraph about `work-types.json`, the link "Read the findings", and the part
"Checks before the merge". Its answers are in the step boxes, and the security
pass is a fact. These stay: Your action, The worker now, the reason of a job that
waits or stopped, and the labels that do not agree with the status comment.

**The repository.** The dialog offers names only, and only for a file with two or
more repositories. The words "snapshot" and "Source:" are gone from the page. The
one exception is the button "Open a snapshot file" on a page with no file. The
live source is gone from `data.js`: it only answered Not known (SF-APP-PROBE-1).
SF-APP-PICKER-READ-1 closes with it. SF-APP-MANY-REPOS-1 is new.

**Not shown until there is data.** The parts that could only say "Not known yet"
are gone from the page. The table above names each one and its open item.

**Mutation checks of this round.** Appearance: 20 applied, 20 caught. The second
check of the review: 13 applied, 13 caught. One of them, the focus after a pick,
had no test at first. The details, the settings and the repository: 48 applied,
46 caught. One that was not caught broke a second guard that did nothing, so the
guard was removed. The other, a CI run with a bad address, had no test. It has one
now, and its second run was caught.

**Looked at.** The demo in both looks at 1440 and 390 pixels wide, and the page
with no file beside it. A live read of the public sandbox through `Start-SfApp`,
with one merged job: its details, each page and the phone width.

## The last round (2026-12-31)

**The re-check of the review: two High findings and two notes.**

| Finding | What changed |
|---|---|
| Review and CI showed an answer about another commit as SHIP, Passed or Failed | An answer counts only on the head commit, or on the commit that merged. For another commit the box says "New review needed" or "New CI run needed". With no head read it is Not known. The security pass has the same rule |
| Merged came from the label alone | It needs the merged pull request, or the merge record when no pull request was read. Else the box, the state, History and Activity say Not known. What is wrong and Problems say why |
| A failed CI job said that it waits for its CI result | It says that CI failed, and that the coordinator starts the builder again. A CI result run on the head goes before the older status comment, with the rule of `Get-SfCiResultOnCommit` |
| A stopped job showed its last answers in green | It says "Last answer: SHIP", and no box is green |

The old test held the wrong rule for Merged and for the commit. It is corrected.
The demo job 109 gave a reason that the step table does not have: a failed CI has
no limit of rounds. Now its third review says FIX FIRST, with the reason of the code.

**The walk of the coordinator session, eight points.**

1. The pause dialog says what the pause does for the owner, in two sentences. The
   reason about the GitHub account shows only when the write is refused.
2. A row that says nothing does not show. The table below names each one.
3. Complexity says "Not set. The default applies." one time in each row.
4. "Layer-2 scan" is "Claude Security scan" on the page.
5. Connections says one local time at the top. Its rows say Read, or Not known with
   the reason. The row of `Start-SfApp` shows only when that read failed.
6. A backlog with no job says it one time, and says how to add work.
7. A job's merge and its merged pull request are one line in Activity.
8. The page says "status" and "job ticket" where it said "status comment", and it
   names no folder of item files.

| Hidden row | When it does not show | When it shows |
|---|---|---|
| Public repository (Releases, Repository) | Not set or None, and no later release step is in the public repository | A value, Not known, or such a step: the factory refuses the file without the value |
| Later release steps (Releases) | Not set or None: nothing uses it yet | A value, or Not known |
| Lock issue of the coordinator (Connections) | Not set, and `routines-coordinator` and `azure-functions-coordinator` are Off or not in the registry | A value, Not known, one of them not Off, or a registry that was not read |
| Azure region of the coordinator (Connections) | Not set, `azure-functions-coordinator` is Off or not in the registry, and the merge call is not `azure-functions` | A value, Not known, one of these two needs it, or a registry that was not read. Without a needed region, the coordinator stops its run |
| Paths that need no test record, test command, test files (Safety) | The file has no test record check | The file has the check, or a check that the app cannot read. The row of the check itself always shows |
| Builder slots kept for later versions, and each limit of one version (Rules) | Not set: nothing uses them yet | A value, or Not known |
| Paid tests (Spend limits) | None: nothing uses them yet | A value, or Not known |
| Probes of a work type | None in the registry: nothing uses them yet | A value, or Not known |
| The read of the source (Connections) | The read worked: its time is at the top | The read failed |

A heading with no row under it does not show.

**Mutation checks of this round.** 66 applied, 66 caught. Four had no test at
first: the lock issue with no registry read, and three rules of Connections.

**The second re-check, three findings.**

| Finding | What changed |
|---|---|
| The merge command stayed after CI failed or ran again on the head | The command shows only with a CI result that passed on the head. After a fail or during a new run, The worker now says what comes next. With no known result, Ready to merge is Not known, with the reason. The copy checks it again |
| The Azure region was hidden while the coordinator stopped its run for it | A value that the factory refuses to miss shows, with "The factory needs this value." Each other hidden row was checked against its reader: the lock issue and the public repository have the same rule |
| "Next, the guard checks the merge" with no SHIP on the head | The page says that the head has no SHIP, and that the coordinator makes the job wait for the owner |

Mutation checks: 21 applied, 21 caught. No picture was made in this part, and no
guide picture is old.
