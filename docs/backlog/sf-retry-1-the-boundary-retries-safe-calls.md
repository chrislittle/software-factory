# SF-RETRY-1: the boundary retries a safe GitHub call, and never a call that can act twice

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Open work | 71 | **SF-RETRY-1** | **One failed GitHub call makes a job wait for the owner, and the wait stays after the cause is gone** |

## What it is

Design section 14.1 (decided 2026-11-29 from SF-ARCH-REVIEW-1). Today the
boundary's general REST call (`src/SoftwareFactory/Private/external/GitHubRest.ps1`)
makes one `gh` call and throws on a failure. This item builds the retry rule
of section 14.1 in that one call:

- A GET, a label add, a label remove and a comment edit are retried at most
  3 times (at most 4 calls).
- The wait before a retry is the `retry-after` header. With
  `x-ratelimit-remaining` at 0, it is the time in `x-ratelimit-reset`. For a
  rate limit with neither header, it is at least one minute, then longer
  for each retry. For no answer or a 5xx, it is 2, then 4, then 8 seconds.
- Read GitHub's best-practices page again before the build
  (https://docs.github.com/en/rest/using-the-rest-api/best-practices-for-using-the-rest-api;
  read 2026-11-29: "wait at least one minute" with neither header, back off
  exponentially, stop after a set number of retries). Check the 2, 4, 8
  second waits for a 5xx against it, and change design section 14.1 first
  if the page asks for more.
- A retry follows no answer, a 5xx, a 429, or a 403 for a rate limit. No
  other answer is retried (for example 404, 409 or 422).
- A new comment (POST), a new pull request (POST) and the merge call (PUT)
  are never retried. An error after such a call is Not known.
- At least 1 second passes between two writes.
- The merge command's own `gh` calls move behind this call.

The open coordinator branch (SF-COORDINATOR-1) changes `GitHubRest.ps1`.
Build this after it merges, or merge it in first.

## What it must prove

- Pester tests with the `gh` call mocked: a 502 twice, then an answer, gives
  3 calls; 4 failures throw; a failed comment POST gives 1 call; a 404, a 409
  and a 422 each give 1 call; a `retry-after` of 5 waits 5 seconds (the wait
  is mocked, so the test does not sleep).
- Two writes in a row have at least 1 second between them.
- The merge PUT is never retried, with a mutation that adds it to the safe
  list and fails a test.
- Each rule has its mutation check.
