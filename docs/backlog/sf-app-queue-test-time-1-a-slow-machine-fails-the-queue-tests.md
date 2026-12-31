# SF-APP-QUEUE-TEST-TIME-1: a slow GitHub machine fails the tests of the request queue

**DONE 2026-12-31.** PR: fix/sf-app-queue-test-time-1-a-slow-machine-fails-the-queue-tests.

> **Open board** | Closed since this list was last checked | 1 | **SF-APP-QUEUE-TEST-TIME-1** | 2026-12-31. **A slow GitHub machine no longer fails the tests of the app's request queue.** |

## What was wrong

The run on main for commit 76bdc5d1 failed in one test of
`tests/unit/AppServer.Tests.ps1`: "Expected 72, but got 61". The same commit
content passed on its pull request. The test ran the request loop of
`Start-SfApp` for 1 second, and then counted the answers. Two more places in
`AppServerStall.Tests.ps1`, and one more in `AppServer.Tests.ps1`, had the same 1 second.

## What it must prove

- The loop in these tests ends when the last request has its answer.
- A loop that does not answer each request still fails the test.
- The test of the time limit itself keeps its 1 second.

## Done (2026-12-31)

- `tests/unit/_AppQueueListener.ps1` holds the stand-ins for the listener. The
  wait after the last request ends the loop. The limit of 60 seconds is only a
  stop for a loop that hangs. No product code changed.
- The review found the same kind of defect in two more places, and both are
  corrected here. `Invoke-SfStallRun` ran the real loop for 4 seconds; it now
  ends when its client has its answers. A test of `CiContinueOnError.Tests.ps1`
  gave a read 3 seconds; it now has 30, and a larger input.
- The review also found two assertions that could not fail: they counted in the
  scope of the module and read the count of the test. Both now use a list that
  the test owns.
- Mutation checks: 6 applied, 6 caught. The independent review applied 8 more, and
  all 8 were caught.
