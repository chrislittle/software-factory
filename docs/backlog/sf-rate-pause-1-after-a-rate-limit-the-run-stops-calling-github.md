# SF-RATE-PAUSE-1: after a rate limit, the run makes no more GitHub calls until the limit ends

**OPEN.** Filed 2026-11-29 by SF-RETRY-1. Kind: code.

> **Open board** | Open work | 85 | **SF-RATE-PAUSE-1** | **After a rate limit, the coordinator run goes on calling GitHub for the other jobs** |

## What it is

SF-RETRY-1 built the retry of design section 14.1 in the one GitHub call
(`Invoke-SfGitHubCall`). Each call reads the rate limit headers of its own
answer only. When a wait is longer than 60 seconds, the call fails at once,
and the read gives Not known.

The coordinator run then goes on to the next job
(`Invoke-SfCoordinatorRun`), and its first call goes to GitHub again while
the limit holds. GitHub's rate limit page
(https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api,
read 2026-11-29) says that an integration that goes on while it is limited
can be banned.

The fix: keep, in the process only, the time until which GitHub limits the
calls (from `retry-after` or `x-ratelimit-reset`). A call before that time
does not run gh. It fails at once with the same Not known, and says until
when GitHub limits the calls. Design section 14.1 gets the rule first.

## What it must prove

- A Pester test: a GET gets HTTP 403 with `x-ratelimit-remaining` 0 and a
  reset 10 minutes away; the next GET in the same process makes no gh call
  and throws; a GET after the reset makes its call.
- A test that `retry-after` sets the same time.
- A mutation that removes the check makes a test fail.
