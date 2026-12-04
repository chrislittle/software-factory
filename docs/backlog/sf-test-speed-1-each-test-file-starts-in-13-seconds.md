# SF-TEST-SPEED-1: each test file takes about 13 seconds to start on Windows

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: tools.

> **Open board** | Assessed and recorded, not wanted yet | 10 | **SF-TEST-SPEED-1** | **Each test file takes about 13 seconds to start on Windows, before its first test** |

## What it is

The review measured about 13 seconds of fixed time for each test file on
Windows. Every test file pays it, so the full suite pays it once for each
file. The cause is not measured: the module import, the external-call
guard, or the runner's Pester check.

Impact Low. Recorded so that the cost is known.

Added 2026-12-04 by SF-CI-TEST-TIMEOUT-1: the suite also gets slower in CI as
items add tests. The tests job on GitHub took 5m42s to 8m38s on 2026-12-04,
and two runs on main passed the old limit of 10 minutes. The limit is now 30
minutes. A faster suite in CI is part of this item.

## What it must prove

- The start time of one test file is measured in its parts, and the largest
  part is named here.
- If a change makes it faster, the full suite still finds the same tests
  (the count before and after is equal).

Found again by SF-SECURITY-REVIEW-1 (SR-07), 2026-11-29: each test file takes about 13 seconds to start, and the full suite took 736 seconds on Windows 11 (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
