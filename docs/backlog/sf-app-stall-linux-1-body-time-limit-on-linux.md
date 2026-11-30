# SF-APP-STALL-LINUX-1: prove on Linux that the app server's body time limit is for the whole body

**OPEN.** Filed 2026-11-30 by SF-APP-STALL-1. Kind: code.

> **Open board** | Open work | 20 | **SF-APP-STALL-LINUX-1** | **Prove on Linux that a body sent one byte at a time cannot stretch the time limit of Start-SfApp** |

## What it is

SF-APP-STALL-1 gave `Read-SfAppHttpBody` one time limit for the whole body
of a request. Its mutation M3 (a limit for each read) made no test fail on
Windows. On Windows, HttpListener gives the whole body in one read, after
the last byte (measured 2026-11-29), so M3 is equivalent there.

On Linux, .NET has its own HttpListener. Whether it gives a body that comes
one byte at a time in several reads is not measured. If it does, a limit for
each read lets a holder of the session token hold the loop for longer.
Only the page holds that token, so the impact is Low. The WSL Linux of the
build PC refused every loopback connection, so the test did not run there.

## What it must prove

- The test "a body sent one byte at a time gets 408 at the limit"
  (`tests/unit/AppServerStall.Tests.ps1`) passes on a Linux runner.
- With mutation M3 of SF-APP-STALL-1 applied on Linux, that test fails, or
  a measurement shows that Linux also gives the body in one read (then M3 is
  equivalent there too, and the Done section says so).