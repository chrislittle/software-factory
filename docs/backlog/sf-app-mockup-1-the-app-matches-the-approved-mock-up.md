# SF-APP-MOCKUP-1: the app that Start-SfApp serves looks and works like the approved mock-up

**DONE 2026-11-29.** PR: feat/sf-app-mockup-1. Filed 2026-11-29 by the owner. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-MOCKUP-1** | 2026-11-29. **The app that Start-SfApp serves has the layout, look and navigation of the approved mock-up, with real data only** |

## What it is

The owner approved a mock-up of the Software Factory app: a desktop console
with a dark status bar and navigation rail, a Live view of the stages with
their stations and job tokens, a side panel (Your actions, Problems,
Activity), table screens, a panel for each job, dialogs, and a light and a
dark theme. Colour marks only what needs a person.

The owner said on 2026-11-29 that the app that `Start-SfApp` serves is
nothing like that mock-up. That is a defect: SF-APP-1 and SF-APP-LOCAL-1
built the data and the server, and the page shows a plain list of columns.

Related: SF-APP-1 (the first slice, the snapshot readers), SF-APP-LOCAL-1
(the local server and the pause), SF-APP-ANY-1 (a viewer that needs no
Claude).

The rules for the rebuild:

- The mock-up names another project and its product words. None of those
  words goes into the app. The app uses the factory's own nouns and the
  vendors' current names.
- Every number and state comes from the app snapshot. A part that the
  snapshot cannot fill shows "Not known" or "Not known yet", never example
  data.
- The only owner actions are pause and resume, through `Start-SfApp`. Other
  buttons of the mock-up are disabled with the reason, or left out.
- The local server's security design stays (design sections 11 and 14.6):
  the session token, the fetches only in `src/app/external`, the
  Content-Security-Policy, the fixed list of files.
- Every panel, dialog and menu has Close or Cancel, and Escape (hard rule 10).

## What it must prove

- node tests lift and run each new function of the page (`tests/js/_harness.js`)
  with the app-snapshot sample: the stations, the filters, the tables, the
  work types, the settings, the return path counts and the search. A part
  the snapshot cannot fill is Not known.
- The words gate paints every screen and finds no rejected or product word,
  and no sentence over 25 words.
- Each new rule has a mutation check that a test catches.
- `Start-SfApp` against `factory-sandbox` (read only) serves the page, and a
  screenshot of each screen sits beside the mock-up, with a list of what
  matches and what does not.

## Done (2026-11-29)

**What changed.** `src/app/index.html` is rebuilt on the mock-up's layout:

- a dark status bar: the repository button (opens the picker), the version
  in work, the pause, the coordinator, Problems, Your actions, the source,
  the read time and a search of the job tickets;
- a navigation rail with the 13 screens of the mock-up, and counts;
- the Live view: the six stages (Intake, Design, Build, Review, CI, Merge,
  and Not known when a job is Not known), with stations and job tokens; a
  "Waits for you" station in each stage; one Build station for each builder
  of the registry; the two return paths drawn above the stages; the filter
  bar; arrange by stage or by where each job runs; the side panel beside the
  stages from 1760 pixels, under tabs below that (as in the mock-up);
- table screens that sort, filter and page: Backlog (the job tickets by
  state), History, the open pull requests;
- the Set up screens from the registry and the settings file: Work types
  (with a panel for each), Routing rules, Version rules, Compute, Settings;
  Connections from the app's own reads;
- a panel at the side for each job (Overview, GitHub issue: the gates, the
  labels, the status comment, the GitHub links), the picker and the Pause
  dialogs, a message after the pause answer, and the light and dark theme.

Every number comes from the app snapshot. The parts it cannot fill say "Not
known yet" and why: the released versions and the plan, the release checks,
the head of `main`, the worktrees, the trends, the job times, the item files
with no job ticket, the sign-ins and the runner machines. The Design stage
says that the step table has no design state. The pause shows Not known until
`Start-SfApp` answers an action, then the pause it read back. The Release
button is disabled with the reason. No other owner action is on the page.
None of the mock-up's target words is in the page; the words gate paints
every screen.

The security of the local server is the same: `src/app/external/data.js` and
the session token flow did not change, the server still serves the same two
files, and the Content-Security-Policy did not change. It loads no font from
the web, so the page asks for IBM Plex only when the PC has it (SF-APP-FONTS-1).
The screen in the address fragment is read before the session, and the launch
token is no screen.

**Tests.** `tests/js/app-console.test.js` (new, 34 tests) lifts every
function of the page with the new `liftPage` of `tests/js/_harness.js` (2 new
harness tests) and drives it with the app-snapshot, work-types and
target-settings samples. `app.test.js`, `app-server.test.js` and
`app-words.test.js` now use `liftPage`; three assertions were rewritten on
purpose, each with a comment: the parts are picker, pause, job, type and
search (Connections became a screen); the Problems count has its colour
class; the pause answer also shows a message and sets the status bar's pause.
A new server test holds that an answer with no pause read leaves the pause
Not known. The words gate now paints every screen, both arrangements, the
narrow tabs, every job and work type panel and the search.

**Mutation checks: 42 applied, 42 caught.** screenOf (only a screen key); the
owner's station; the Not known stage only when needed; sent back needs an
open stage; problems include a refused status; the work type filter; places
hold open jobs only; a place with nothing on is left out; the return count is
Not known when unread, and counts past round 1 only; docOf for a missing file
and a failed read; routing skips a builder to prove, and keeps the order; the
shared limit words; a version limit not set; the version in work Not known
when unread; the control issue not set; a page past the end; the sort
direction; the Backlog Not known tab; the merge time from the merged pull
request, and Not known for a merged job with none; a failed pull request read
is Not known; open pull requests only; the gates Not known with no status;
security not needed; the search limit; the rail count Not known, with no 0;
Pause only when served; the pause words from the answer; the status bar's
pause only from the answer; the message after the answer; the stage under the
panel title; the 1760-pixel side panel; the narrow view opens on Flow; Close
on the search, its button, and the panel's button; the disabled Release
button; liftPage refuses an empty file. Four survived the first run (sent
back, the control issue, the Backlog tab, the rail count) and one did not
apply; each got its test, and the second run caught all.

**Measured.** `Start-SfApp` against `factory-sandbox`, read only (no pause),
in the built-in browser at 1600 and 1800 pixels, at phone width (375 pixels,
no sideways scroll) and in the light theme. Each screen, the job panel, the
search, the picker and the Pause dialog (cancelled) were compared with the
mock-up served from a local copy. The run found two defects, each fixed with
a test: a merged job with no merged pull request said "None" for its merge
time (now Not known), and the side panel took the stages' width below 1760
pixels (now under tabs, as in the mock-up). `Start-SfApp` holds the page from
its start, so a change to the page needs a new start; that is the fixed list
of files of design section 11, not a defect.

**What differs from the mock-up, and why.** The example data and the
mock-up's own controls (run the example, example states) are gone. The
mock-up's owner actions (approve, decide, merge, scan records, priority,
versions, limits, work type switches, rules) are left out or disabled:
SF-APP-ACTIONS-1. The screens the snapshot cannot fill say Not known yet:
SF-APP-VERSIONS-DATA-1, SF-APP-TRENDS-DATA-1, SF-APP-REPO-DATA-1,
SF-APP-BACKLOG-DATA-1, SF-APP-CONNECTIONS-DATA-1. The return path counts over
time and a side panel that follows the filter bar stay with SF-APP-LIVE-2.
The fonts: SF-APP-FONTS-1. The pause before an action: SF-APP-PAUSE-STATE-1.
The registry of the sandbox still names a product by its old name; that is
the catalogue's display names of SF-PRODUCT-NAMES-2.

**New items filed:** SF-APP-VERSIONS-DATA-1, SF-APP-TRENDS-DATA-1,
SF-APP-REPO-DATA-1, SF-APP-BACKLOG-DATA-1, SF-APP-CONNECTIONS-DATA-1,
SF-APP-FONTS-1. SF-APP-LIVE-2 now says what is left of it.

**Review round 1 (independent review: FIX FIRST).**

- MUST FIX, High: the page showed closed issues as live work. A closed issue
  keeps its labels, because the coordinator does not read closed issues, and
  the page decided from the labels only. In `factory-sandbox` it showed 13
  open jobs, 10 problems and 1 action, while one issue was open. Fixed: the
  job view carries `open` from the snapshot. A closed issue leaves the Live
  view, Your actions, Problems and every open count. It shows in History as
  Closed, with its last labels said as history, and its panel says why the
  labels are old. A closed issue with a Merged or Stopped label stays merged
  or stopped. The rule is in `docs/design.md` section 11. After the fix the
  sandbox shows 1 open job, 0 problems and 0 actions. This was on `main` from
  SF-APP-1; this branch fixes it.
- SHOULD FIX: the escaping of four texts from GitHub had no test. One test
  now paints every screen, both arrangements, the narrow tabs, every job
  panel tab and the search with a hostile title, item and reason. A mutation
  of each of the four escapes is caught.
- NOTE: the message after the pause answer is now a part, with Close and
  Escape (hard rule 10).
- NOTE: the job panel said "No pull request closes this job ticket yet". It
  now says only what was read: "Not known: no pull request read for this job
  ticket."
- Gaps from the mock-up that the snapshot can fill, now filled: each Build
  station says "Running now" and its limit from the registry, with the
  slots of a shared limit; the CI station says that the runner machines are
  Not known yet; the filter bar has View, Builder and Version (Version is
  disabled: Not known yet); the job panel has Where, Builder (with the
  model) and CI runners, and a Backlog file tab (the item ID; the file is
  Not known yet); the status bar has the Released, main and Connections
  chips beside the source.
- Found on the second sandbox run, fixed with a test: History's summary
  counted closed issues as stopped.

Tests: `tests/js/app-review-1.test.js` (new, 9 tests). The parts lists of
`app.test.js` and `app-console.test.js` now hold the message part, rewritten
on purpose with a comment. The words gate paints the Backlog file tab and a
closed issue. Mutation checks of this round: 35 applied, 35 caught; the 42 of
the first round, run again on the new code, 42 caught.

What still differs from the mock-up, and why: Group and saved views of the
filter bar (SF-APP-SAVED-VIEWS-1, new); the version, released versions and
the plan (SF-APP-VERSIONS-DATA-1); main's CI result and the worktrees
(SF-APP-REPO-DATA-1); the item file (SF-APP-BACKLOG-DATA-1, which now names
the panel's tab too); the runner machines and the sign-ins
(SF-APP-CONNECTIONS-DATA-1); the counts over time (SF-APP-LIVE-2,
SF-APP-TRENDS-DATA-1); the owner actions (SF-APP-ACTIONS-1); the mock-up's
batch chip, which names no factory part, is left out.

**Re-review.** The "Open jobs now" count of the Work types screen, its work
type panel and the Compute screen still counted closed issues: 2 for one
work type in `factory-sandbox`, where 1 was open. Both counts now take open
issues only (`isLive`). The closed-issue test covers both screens, and a
mutation of each count is caught (2 applied, 2 caught). A search of the page
for every filter of the jobs found no other count of open jobs that reads
the labels alone: the station lists filter lists that are already open, and
the search and the filter bar's total count every job ticket in the read, and
say so.
