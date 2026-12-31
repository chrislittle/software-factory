# SF-APP-READ-GROWTH-1: the app snapshot reads open job tickets, and closed ones only since the last tag

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Open work | 79 | **SF-APP-READ-GROWTH-1** | **Each app snapshot reads every job ticket ever made, so it grows with the history** |

## What it is

The review counted the reads of `tools/Export-SfAppSnapshot.ps1`: 5 reads,
plus 1 for each job ticket ever made, plus 1 for each job's pull request. It
reads issues with `state=all`. The snapshot reads open job tickets, and
closed ones only since the last release tag. Older jobs show in History from
another read when the owner asks for them.

## What it must prove

- A Pester test with the boundary mocked: 3 open job tickets and 50 closed
  ones, 2 of them after the last tag, give exactly 5 job ticket reads.
- With no tag, the closed job tickets of the last 30 days are read; this
  item writes that rule into `docs/design.md` section 11 first.
- A mutation back to `state=all` fails a test.

## Note (2026-12-31, SF-APP-ONE-JOB-1)

This matters more now. The page of `Start-SfApp` reads again by itself, and it
chooses the time to the next read from the count of requests. With 200 job
tickets, one read is about 200 requests, and the page then waits about 5
minutes.
