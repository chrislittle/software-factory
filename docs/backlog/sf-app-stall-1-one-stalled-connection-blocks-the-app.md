# SF-APP-STALL-1: one connection that holds back its body no longer stops Start-SfApp

**OPEN.** Filed 2026-11-29 from the independent review (SF-SECURITY-REVIEW-1, findings SR-09 and SR-10). Kind: code.

> **Open board** | Open work | 10 | **SF-APP-STALL-1** | **One connection that holds back its body stops Start-SfApp from answering the page** |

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
