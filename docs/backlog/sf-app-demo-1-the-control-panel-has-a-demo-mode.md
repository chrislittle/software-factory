# SF-APP-DEMO-1: a newcomer can see the control panel with sample data and no target

**DONE 2026-11-29.** PR: feat/sf-app-demo-1. Filed 2026-11-29 by SF-README-REVIEW-1 at the owner's request. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-DEMO-1** | 2026-11-29. **A newcomer can see the control panel with example data: Start-SfApp -Demo, or src/app/demo.html as a local file.** |

## What it is

`Start-SfApp` serves the control panel for one target repository. It reads
that target with `gh`. A newcomer who has no target yet, or who wants to
look before the bootstrap, cannot see the page at all.

A demo mode shows the page with the factory's own sample data
(`schemas/samples/`), reads no repository and writes nothing. The page says
clearly that the data is sample data, on every screen. No owner action
reaches GitHub in the demo mode.

README.md names this item under "Coming". Change that line when this item
closes. Change `docs/design.md` section 11 first.

## What it must prove

- A node test drives the page in the demo mode with the samples: every
  screen shows the sample-data notice, and no fetch leaves the page.
- A Pester test: the demo mode makes no call through the boundary, and an
  owner action in the demo mode reaches no write.
- A mutation check on each rule (the notice, the no-write rule).

## Done (2026-11-29)

**What was built.** The demo mode of design section 11 (The demo mode),
written into the design first.

- `Start-SfApp -Demo [-Port] [-Minutes] [-NoBrowser]`: a second parameter
  set with no repository and no `gh`. It opens `/?demo#launch=<token>`. It
  keeps every rule of the local server: 127.0.0.1, the launch and session
  tokens, the Host and Origin checks, the fixed list of files, the time
  limits and the same headers and Content-Security-Policy. Its list of files
  adds `demo/demo-snapshot.js`. `GET /api/snapshot` and `POST /api/action`
  get HTTP 403 and call no boundary function, so a page without `?demo`
  cannot show the example data without the notice.
- The page with `?demo` reads the example data from the script
  `demo/demo-snapshot.js`, in the data interface (`openDemoSource`). It makes
  no fetch for its data. Every screen starts with "Demo: example data.
  Nothing here reads or writes GitHub." The status bar says "Source: Demo,
  example data" and the date of the example data, never "GitHub was read".
  Connections says example data for each read.
- The pause works in the demo and changes only the page (`runOwnerAction`,
  `demoOwnerAction`). It starts off, and the status bar follows each change.
  The repository picker offers only the demo source.
- As a local file, with nothing but a browser: `src/app/demo.html` only sends
  the browser to `index.html?demo`. Why this and not a second page: one page
  holds the screens, so the demo cannot drift from the real app, and a
  double click cannot add `?demo` to an address. Measured 2026-11-29:
  Microsoft Edge (headless) opened `demo.html` as a local file and showed the
  demo with the example data.
- The example data: `src/app/demo/demo-snapshot.json`, an app snapshot
  (schema `app-snapshot`, no schema change) with one repository,
  `contoso/example-app`, 17 job tickets at every stage (to sort, ready,
  building in 3 work types, review, CI, waits for you at 3 stages, sent back
  in rounds 2 and 3, a failed CI result, a Not known state and a Not known
  status, merged, stopped, closed) and 9 pull requests. The settings file and
  the registry come from the schema samples, with current product names.
  `tools/Update-SfAppDemo.ps1` writes the script file from it and refuses a
  file the schema refuses. CLAUDE.md lists it under Generated files.
- README.md: "The demo of the control panel" says how to run it. The line in
  "Coming" is gone.

**Found on the way, and fixed here.**

- After an answer to a pause, the status bar did not repaint until the next
  paint, also outside the demo. `onClick` now repaints the page.
- The README command check read every mandatory parameter of every
  parameter set, so `Start-SfApp -Demo` failed it. It now reads the set that
  the shown parameters choose, as PowerShell chooses it (the default set when
  several fit), and says when no set has the shown parameters together.
- A demo screen with a table shrank the table. The screens in the demo now
  keep their height (found in the screenshots).

**Tests.** `tests/js/app-demo.test.js` (17 node tests): the script and the
JSON hold the same data; the data has every stage and only contoso links;
`?demo` and nothing else asks for the demo; the demo source loads the script
and is Not known when it fails; a demo page makes no fetch for its first
source, served by Start-SfApp, as a local file or from another host; the
session keeps `?demo` in the address; all 13 screens, wide and narrow, show
the notice at the top in the demo and never outside it; the status bar and
Connections claim no GitHub read; the click handler of the page sends
nothing in the demo and one action outside it, and the status bar follows;
the picker and a source change read nothing in the demo.
`tests/unit/AppDemo.Tests.ps1` (26 Pester tests): the parameter sets; the
demo address with the launch token, printed with no token; the session that
Start-SfApp makes serves the page and the script, refuses api/snapshot and
api/action, and calls no boundary function (each one mocked to throw, with
the external guard on); the Host, Origin and session rules in the demo; the
same headers and Content-Security-Policy; the example data against the
app-snapshot, job-status, target-settings and work-types schemas; only
contoso; the script file is what the tool writes; the tool refuses a bad
file; `demo.html` holds no script. `tests/unit/ReadmeQuickStart.Tests.ps1`:
5 parameter-set cases. `tests/js/app-server.test.js`: lifts the new
functions.

**Mutation checks: 29 applied, 29 caught.** The notice on every screen; the
demo action sends nothing; onClick passes the demo; the status bar repaints;
the demo Pause button; the bar claims no GitHub read; the picker offers only
the demo; a source change reads nothing in the demo (the first run caught it
by a throw; the test now stubs every source, and the second run caught it by
the reads); the Connections rows and fact; the demo words of the Pause part
and of Settings; the start pause off; the first source makes no fetch;
`demoAsked` takes only the name demo; the demo source is Not known on a
failed load; the session keeps `?demo`; the server refuses /api/ in the
demo; the demo file only in the demo list; the request check uses the demo
list; the launch address has `?demo`; the session Demo flag; the start lines
say demo; Start-SfApp opens the demo address; Start-SfApp makes a demo
session; the tool refuses a bad file; the script file matches the JSON
(Pester and node); the README check takes the default set (the first run
survived, because the test counted problems only; it now asserts the words,
and the second run caught it).

**Left out, each its own item.**

- SF-APP-DEMO-BROWSER-1: the node tests drive the page with a stand-in
  document. No automated test loads the page in a real browser as a local
  file.
- A module from the PowerShell Gallery has no `src/app`, so also no
  `src/app/demo`. SF-APP-LOCAL-2 already holds that.

**Review round 1 (independent review of b26f9a4: FIX FIRST).**

- MUST FIX 1: Connections in the demo said "The app shows what GitHub said
  at the read time". Fixed: the demo has its own note. The test now holds
  every screen and every part that opens to a list of claim shapes (a
  GitHub read, a write, "Act on GitHub", a real link), each shape planted.
- MUST FIX 2: the job panel and the work-type panel showed example data
  with no notice, and below 700 pixels the panel covered the notice. Fixed:
  in the demo every part that opens shows the notice, the panels under
  their header. The parts that open, checked in the demo: the job panel
  (each job, each tab), the work-type panel (each work type), the
  repository picker, the Pause part (each state), the search results and the
  message at the bottom. The notes that stay on screen: the notice at the
  top of each screen, the source in the status bar, the Connections note
  and the note of Your action in the job panel. Each is tested through the
  page's own functions, and through `paintParts` for the parts that open.
- NOTE: the Pause part said "Start-SfApp writes to GitHub" while the demo
  changed the pause. Fixed: the demo has its own words, and the message at
  the bottom says "The demo pause: On. Nothing went to GitHub."
- NOTE: the links of the example data went to a GitHub 404. Fixed: in the
  demo they are words with "example link, not on GitHub", in the side
  panel, the Repository screen and the job panel. Design section 11 says so.
- Main moved (PR 50 rewrote README.md): merged, main's structure kept, and
  its "Coming: a demo mode" line now says how to run the demo.
- Mutation checks of the round: 17 applied, 17 caught (the Connections
  note; the notice in a panel, a dialog and the search; the Pause demo
  words; the example link; the demo words of Your action; the message; the
  links of the side panel, the Repository screen and the job panel; and
  `paintParts` passing the demo to each part, which first survived and now
  has its own test). In all: 46 applied, 46 caught.
