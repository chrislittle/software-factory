# SF-APP-STALL-1: one connection that holds back its body no longer stops Start-SfApp

**DONE 2026-11-30.** PR: fix/sf-app-stall-1.

Filed 2026-11-29 from the independent review (SF-SECURITY-REVIEW-1, findings SR-09 and SR-10). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-STALL-1** | 2026-11-30. **Start-SfApp reads a request body only after the Host, Origin and token checks, with a time limit, so one stalled connection no longer stops the app** |

## What it is

`Start-SfApp` answers one request at a time, in one loop
(`src/SoftwareFactory/Private/external/AppServerListener.ps1`). Before this
item, the loop read the body of every request with a blocking read, and it
read the body BEFORE the Host, Origin and token checks. A connection that
sends its headers with a `Content-Length` and never the body held the loop.

Finding SR-09 (Low, measured on Windows 11 with `Start-SfApp -Demo`): while
one such connection stood open, `GET /` got no answer in 20 seconds. Any
program on the PC, of any account, could keep the control panel dead.

Finding SR-10 (Low): the launch token is in the browser's command line and
on the console. A program that reads it first gets the session. The page
then said only that the address works once, and to start `Start-SfApp`
again. The old run, with the other program in it, kept running.

The fix:

- The loop checks the Host, the Origin and the session token from the
  headers first. It reads a body only for a request that passed them, and
  only for `POST /api/action`, the one path that takes a body.
- It reads that body with a size limit (4096 bytes) and a time limit (3
  seconds for the whole body). A body that does not come in time gets HTTP
  408 and never reaches the handler, and the loop goes on.
- A request with a body that the loop did not read gets its answer with
  `Connection: close`, so no unread byte is read as a new request.
- When the server refuses the address, the page and the server's reason say
  that another program can have taken the session, and tell the owner to
  stop `Start-SfApp` and start it again.

## What it must prove

- A listener test on a real HttpListener: while one connection holds back
  the body it announced, a second request gets its answer within 2 seconds.
- A request with a wrong Host, or with no session token, whose body never
  comes, gets HTTP 403 at once.
- A request with the session token whose body does not come in time gets
  HTTP 408, the handler never sees it, and the next request gets its answer.
- Every socket and wait in the tests has a hard limit, so a mutation that
  removes a limit fails a test and does not hang it.
- A mutation that reads the body before the checks, and a mutation that
  removes the time limit, each make a test fail.

## Done (2026-11-30)

**What changed.**

- `Read-SfAppHttpRequest` reads the headers only, and says `HasBody`. The new
  `Read-SfAppHttpBody` reads a body with a size limit (4096 bytes) and one
  time limit for the whole body. A body that is not all there in time is
  `TimedOut`.
- `Invoke-SfAppListenerLoop` has a new mandatory `-TakesBody` rule and
  `-BodyMilliseconds` (default 3000). It reads a body only when the rule says
  yes. A timed-out body gets `New-SfAppBodyTimeoutAnswer`: HTTP 408, an
  app-action-answer with result `refused` and "It wrote nothing", and the
  handler never sees the request. A request with a body that the loop did not
  read all of gets `Connection: close`. A connection that cannot take its
  answer is dropped (`Abort`).
- `Test-SfAppRequestTakesBody` (pure, `Private/app/AppServer.ps1`): yes only
  when `Get-SfAppRequestCheck` gives `action`, so only `POST /api/action` with
  the right Host, Origin, session token and media type. `Start-SfApp` gives
  the loop this rule with the session of its run.
- SR-10: the server's reason for a spent launch token, and the page's
  `SERVER.launchRefused`, say that another program can have taken the
  session, and tell the owner to stop `Start-SfApp` and start it again.
- `docs/design.md` section 11 (The local server) says both rules.

**Tests.** New `tests/unit/AppServerStall.Tests.ps1` (23 cases). Five run the
real loop on a real HttpListener on 127.0.0.1, with raw TCP clients in a
second runspace: a second request is answered within 2 seconds while
another connection holds back its body; a wrong Host and a missing session
token each get 403 in under 1 second with `Connection: close`, with the body
never sent; a request with the session token and no body gets 408 with
`Connection: close`, and the next request is answered; a body sent one byte
each 250 ms gets 408 in under 3 seconds. Every socket has a receive limit,
the client closes every socket at its end, the loop has an end time, and
the wait for the client has a limit of 20 seconds. The other cases drive the
body rule (12 refusals and the demo), the loop with stand-ins (no body read
for a refused request; 408 and no handler call on a time-out), the 408
answer against `schemas/app-action-answer.schema.json`, and the default
limit. `tests/unit/AppServer.Tests.ps1`: Start-SfApp gives the loop the rule
of its own session; the spent-launch reason holds the new words.
`tests/js/app-server.test.js`: the exact words of `SERVER.launchRefused`.

**Measured on Windows 11, PowerShell 7.6.10 (2026-11-29).** With the fix,
while a connection held back its body, `GET /` got 200 in 34 ms; a wrong
Host got 403 in 1 ms. HttpListener handed a body sent one byte each 300 ms
over in one read, after the last byte.

**Mutation checks: 10 applied, 9 caught, 1 equivalent on Windows.**

- M1 the body read before the checks: 4 failed.
- M2 no time limit on the body read: 2 failed.
- M3 a time limit for each read, not for the whole body: 0 failed. On
  Windows this is equivalent: HttpListener gives the whole body in one read
  (measured above), so one read and the whole body have one time limit. On
  Linux, where CI runs, this is not measured: SF-APP-STALL-LINUX-1.
- M4 the body rule says yes for a refused request: 16 failed.
- M5 Start-SfApp gives the loop a rule that is always yes: 1 failed.
- M6 no `Connection: close` for an unread body: 3 failed.
- M7 `Write-SfAppHttpResponse` ignores `Close`: 3 failed.
- M8 a timed-out body goes to the handler: 3 failed.
- M9 the 408 answer says Not known in place of "wrote nothing": 1 failed.
- M10 the spent-launch reason without the stop instruction: 1 failed.

**Found on the way.** The loopback connection does not work in the WSL Linux
of the build PC, so the listener tests did not run on Linux before the push.
CI runs them on Linux. SF-APP-STALL-LINUX-1 holds the M3 check there.

**New items.** SF-APP-STALL-LINUX-1. SF-SECURITY-REVIEW-1 filed SR-10 as SF-APP-LAUNCH-TOKEN-1 on main while this
branch was open. This branch does the page sentence of that item, and adds a
Progress note to it; the item stays open for its other parts.