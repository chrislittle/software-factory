# SF-APP-LOCAL-1: the owner opens the app from his own PC, with no Claude account

**DONE 2026-11-29.** PR: feat/sf-app-local-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-LOCAL-1** | 2026-11-29. **Start-SfApp serves the app on 127.0.0.1 with a fresh read from GitHub and the pause, with no Claude account and no Azure** |

## What it is

The app is a Claude artifact (design section 11). An owner with no Claude
account has no app. The owner's limits for a second home:

- Security comes first.
- The app is never on a public web page.
- It needs no Azure.
- It works for an owner with only Claude and an owner with only GitHub
  Copilot.
- One simple way to install it is best.

The decided direction (SF-ARCH-REVIEW-1, question 9): the SoftwareFactory
module gets `Start-SfApp`, which serves `src/app` on 127.0.0.1 only. `gh`
holds the owner's GitHub sign-in, and the page never gets a token.

This item is the first slice of SF-APP-ANY-1 (a viewer that needs no Claude):
the Live view from a fresh read, and the pause. SF-APP-ANY-1 stays open for
the other owner actions (approve, decide, send back) and the coordinator's
answer to them.

## What it must prove

- `docs/design.md` section 11 has the server's rules, before the code.
- Pester tests drive the request check, the path map and the action map with
  no external call, and each rule has a mutation check.
- node tests drive the page's new data source: it reads `/api/snapshot` when
  `Start-SfApp` serves the page, it reads the snapshot file otherwise, and a
  failed read is Not known.
- A live run on a PC against `factory-sandbox`: a request with no token gets
  HTTP 403, a wrong Host gets HTTP 403, a path outside the fixed list is
  refused, the snapshot loads, and after the stop the port is closed and no
  process remains.

## Done (2026-11-29)

**Design first.** `docs/design.md` section 11 has the subsection "The local
server: Start-SfApp": loopback only, a session token for each run, the Host
and Origin checks, no CORS header, the fixed file list, the snapshot read,
the fixed action list, and why. `docs/schema-changes.md` has the two new
schemas.

**Built (first round).** Review round 1, below, replaced the cookie with a one-time launch token and a session header; the cookie sentences here describe the first round only.
- `Start-SfApp -Repository <owner>/<name> [-Port] [-Minutes 60]`
  (`src/SoftwareFactory/Public/Start-SfApp.ps1`). It is exported by the
  module loader as every Public function is; `SoftwareFactory.psd1` did not
  change (`FunctionsToExport = '*'`).
- The rules, pure, in `Private/app/AppServer.ps1`: the session token (32
  random bytes, compared in fixed time), the cookie (HttpOnly,
  SameSite=Strict, Path=/, its name holds the port), the request check
  (Host, Origin, the token in the first address, the cookie, the path list,
  the method, a POST needs an Origin and JSON), the action document reader
  (schema `app-action`), the action map (`pause` adds `factory:paused` to the
  control issue, `resume` removes it), and the fixed headers.
- One request answered in `Private/app/AppServerRequest.ps1`; one owner action
  in `Private/app/AppOwnerAction.ps1`. The action reuses the factory's own
  boundary functions: the settings file as the merge proof reads it, the
  account that gh uses (refused when it is not in `owners`, with its case),
  `Add-SfJobLabel` or `Remove-SfJobLabel` on the issue number from the
  settings, then the labels and events read again and the pause read by
  `Get-SfControlLabelState`. The answer (schema `app-action-answer`) is done
  only when that read gives what the owner asked for.
- The thin listener in `Private/external/AppServerListener.ps1`: an
  HttpListener on `http://127.0.0.1:<port>/` only, a free port from a
  TcpListener on the loopback address, one request at a time, a wait of at
  most 250 ms so the time limit and Ctrl+C stop it, and the close in a
  `finally` block.
- The snapshot reads moved, unchanged, from `tools/Export-SfAppSnapshot.ps1`
  to `Private/external/AppSnapshotGitHub.ps1`, so the tool and the server
  share one read (CLAUDE.md hard rule 2). SF-APP-SNAPSHOT-BOUNDARY-1 records
  what is left of it.
- The page: a server source in `src/app/external/data.js` (it reads
  `api/snapshot` when the page is on `http://127.0.0.1:<port>`, and the
  snapshot file anywhere else), `sendOwnerAction`, the source named in the
  status bar and in Connections, and a Pause part with Cancel, Close and
  Escape (hard rule 10).
- The Boundary gate now counts an HttpListener, a TcpListener and a Socket as
  network objects, with planted cases.

**Tests (first round).** `tests/unit/AppServer.Tests.ps1` (124 cases): the token, the
cookie, each refusal of the request check, the file list, the action
document beside the schema, the action map, the headers, one request of each
kind, the snapshot built from the boundary reads, the owner action against a
fake GitHub (each refusal writes nothing; a failed write, a failed read back,
a write made through a GitHub App and the other answer are Not known), the
start and the stop, and the listener loop with a stand-in listener.
`tests/js/app-server.test.js` (19 tests): where the page is served, the
server source and its failures, the action request and every answer shape,
the status bar, Connections, the picker and the Pause part.
`tests/js/app.test.js` and `app-words.test.js` read the new part and screens.

**Mutation checks, first round: 62 applied, 62 caught.** 45 in PowerShell: the Host
check, the Origin check, the token in the address (any token, any method,
any path), the cookie check, a POST with no Origin, the JSON media type, the
path compare with no case, GET only for files and the snapshot, POST only for
the action, two cookies, the cookie name with no case, the token compare,
the cookie name with no port, a CORS header, the prefix on all addresses,
the exact fields, version 1, a name given two times, the action name with no
case, pause writes add, HttpOnly, SameSite, the body limit, a bad request
that still runs, the snapshot 502, the action list first, no control issue,
the owner gate, the owner case, a failed account read (it survived first:
the test now checks the sentence), a failed write as done, done without what
the action wants, done without a read, the issue from the settings, the loop
deadline, the loop after a throw, the free port on the loopback address, the
close in the `finally` block, the time limit, the port passed, the minutes
limit, and the gate on listeners. 17 in JavaScript: the protocol, the host and
the port of the served check, the first source, the HTTP status of the
server source, the version, result, paused and lines of an answer, the
action list on the page and its copy of the schema, Pause only on the server
source, Close when done, the escape of answer lines, the Not known pause, the
server source name, and the server source in the picker. One mutation was
not run because it is equivalent: with the settings check removed, a missing
settings file reads as no control issue, which refuses too.

**Measured live on 2026-11-29, first round**, Windows 11, PowerShell 7.6.10, against
`factory-sandbox` (raw HTTP requests to 127.0.0.1, and the desktop app's
built-in browser):
- No token: HTTP 403. A wrong token: HTTP 403. The Host
  `evil.example.com:<port>` or `localhost:<port>` with the right cookie:
  HTTP 403 from Start-SfApp (the system's HTTP layer let these requests
  through).
- The token in the address: HTTP 303 to `/` with the cookie. The page then
  showed `http://127.0.0.1:<port>/`, and `document.cookie` was empty
  (HttpOnly).
- The page and `external/data.js`: HTTP 200, no `Access-Control-` header.
  `/snapshot.json` and `/external/../index.html`: HTTP 404. A path with `..`
  or `%2e%2e` at its start: HTTP 403 "Forbidden URL" from the system's HTTP
  layer, before Start-SfApp.
- A POST from another Origin: HTTP 403. A POST with no Origin: HTTP 403. A
  POST as text/plain: HTTP 415. The action `merge`: HTTP 400, refused, nothing
  written.
- `GET /api/snapshot`: HTTP 200 in 8.6 seconds; the `app-snapshot` schema
  accepted it; 12 job tickets; no failed read. The browser showed "Source:
  Start-SfApp on this PC", the Pause button, and no console error.
- The Pause part opened with Cancel; Escape closed it.
- The pause, with its removal right after (control issue 27): the browser
  pause at 14:05:50 UTC gave "The pause: On."; the removal at 14:06:18 UTC
  gave "The pause: Off.". The control issue has no labels after it. Both
  issue events carry the owner's login and `performed_via_github_app` null.
- Start-SfApp stopped at its time limit and printed "Start-SfApp stopped.
  The port is closed." A connection to the port was then refused, and no
  PowerShell process ran Start-SfApp.

**Found on the way.** A PipelineStoppedException thrown inside a Pester test
stops the whole Pester run, not only the code under test: the Ctrl+C test
throws another exception (comment in the test). A global stand-in for `gh`
called from module code does not see the caller's ErrorActionPreference:
the snapshot tool's stand-in now says Continue itself.

**Left out, each its own item.** SF-APP-LOCAL-2: macOS and Ubuntu, a live
Ctrl+C stop, and the page inside an installed module. SF-APP-PAUSE-STATE-1:
the app shows the pause before the owner acts. SF-APP-ANY-1 stays open for
approve, decide and send back. SF-APP-SNAPSHOT-BOUNDARY-1 stays open for the
check runs shape and its tests.

**Review round 1 (2026-11-29).** The independent review said FIX FIRST.
Each finding and what was done:

- MUST FIX 1: the session cookie held the token, and a cookie is not kept
  apart by port (RFC 6265, section 8.5), so another program on 127.0.0.1
  could collect it. Fixed: no token is in a cookie. The page keeps the
  session token in `sessionStorage` (one origin, so one port, and one tab)
  and sends it in the header `X-Sf-Session` on every `/api/` request; the
  server compares it in fixed time. The page and its script need no token,
  because they hold no data. A new schema, `app-session`, carries the token
  from the server to the page.
- MUST FIX 2: design section 14.6 says a one-time token, and that the server
  opens the page. Fixed: a launch token, separate from the session token,
  works once in a run; a wrong one does not spend it. Start-SfApp opens the
  default browser at `http://127.0.0.1:<port>/#launch=<token>` (the fragment
  never goes in a request). The page removes it from the address bar and the
  history with `history.replaceState` before its first request. With
  `-NoBrowser`, or when the browser does not open, the address goes straight
  to the console. Design sections 11 and 14.6 agree.
- Note a: the guard against a second click while a write runs had no test.
  A node test now drives `onClick`: one write, and a late answer after Close
  paints nothing.
- Note b: a hung `gh` call could keep the server past `-Minutes`. Each
  request now runs in a second PowerShell runspace with a time limit of 120
  seconds, never past the end of the run. At the limit the request stops, the
  `gh` child process ends, and the answer is HTTP 504, Not known (for an
  action: the write can have happened). The factory's shared boundary
  functions keep no time limit of their own: `GitHubRest.ps1` belongs to
  another open branch.
- Note c: the snapshot reasons and the Pause part now name Start-SfApp as
  the reader and the writer (`-Reader` on the snapshot reads; "Start-SfApp
  adds the pause label").
- Note d: no line through `Write-Host` holds a token. Measured 2026-11-29: a
  transcript kept a `Write-Host` line and did not keep a
  `[Console]::WriteLine` line.
- Note e: a refusal of the request (HTTP 4xx with no answer document, which
  Start-SfApp gives only before any write) now says "It wrote nothing."

**Tests, review round 1.** `tests/unit/AppServer.Tests.ps1` now has 140
cases (the launch token once, a wrong one, the fragment address, every
`/api/` path gated by the header, a cookie alone refused, no Set-Cookie on
any answer, the session answer against its schema, the browser start and the
console line, the request deadline, the time-out answers, a real worker
runspace that stops a child process at its limit and still answers, and the
reader name). `tests/js/app-server.test.js` has 32 tests (the session flow
and its order, the header on every request, the 4xx wording, the double-send
guard).

**Mutation checks, review round 1: 91 applied, 90 caught, 1 equivalent.** 59
in PowerShell: the 36 first-round mutations that still apply, and 23 new ones
(the session header on `/api/`, the header against the session token, every
`/api/` path gated, POST and Origin for the session, the launch token once,
its compare and its spend, the fragment, the session answer token, the
refused launch, the deadline inside the run, 120 seconds, the time-out
answer, its action document, the reader name in two places, the worker wait
limit, the worker stop and close, the worker closed in the `finally` block,
the console line only when the browser fails, `-NoBrowser`, and no token
through `Write-Host`). Removing `Stop()` alone is equivalent: `Dispose()`
stops the running pipeline too, and the same test shows the child process
ends; removing both is caught. 32 in JavaScript: the 15 first-round ones
that still apply and 17 new ones; two survived at first (a kept value that is
not a token, a late answer that repainted) and new tests catch them.

**Measured live again on 2026-11-29**, Windows 11, PowerShell 7.6.10,
`factory-sandbox`, three runs:
- Run A (`-NoBrowser`, inside a transcript): the page with no token gives
  HTTP 200 with no Set-Cookie header. With no session token,
  `/api/snapshot` and `/api/action` give HTTP 403. The right session token in
  a cookie and no header gives 403, and the launch token in the header gives
  403. `POST /api/session` from another Origin, with no Origin, or with Host
  `evil.example.com` gives 403. A wrong launch token gives 403 and does not
  spend it. The right one then gives the session token; its second use gives
  403 ("works once"). The Host `localhost` gives 403; `/snapshot.json`,
  `/external/../index.html` and `/api/other` give 404; a path with `..` at
  its start gives 403 from the system's HTTP layer. An action from another
  Origin, or with no session token, gives 403; text/plain gives 415; `merge`
  gives 400. `/api/snapshot` gives 200 in 11.9 seconds, accepted by the
  schema, with 13 job tickets. The transcript held the start lines and no
  token; the address with the token went to the console only.
- Run C (`-NoBrowser`, the desktop app's built-in browser): after the load,
  the address bar showed `http://127.0.0.1:<port>/` with no fragment,
  `document.cookie` was empty, and `sessionStorage` held the session token.
  A reload still read the snapshot. The same launch address in a new tab
  showed "Not known. Start-SfApp refused the address. It works once. Start
  Start-SfApp again."
- Run B (the default browser): Start-SfApp printed "opened the app in your
  browser" and no token. A request 15 seconds later with another launch token
  got "works once, and it is used": the default browser kept the fragment and
  the page spent the token.
- Each run stopped at its time limit; each port then refused a connection,
  and no PowerShell process ran Start-SfApp.
