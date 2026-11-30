# SF-CI-WINDOWS-1: the factory's CI runs the tests on Windows too

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: CI. Waits for the owner's spend decision.

> **Open board** | Waiting on the owner | 10 | **SF-CI-WINDOWS-1** | **The factory's CI tests on Linux only, and the owner and most builders use Windows** |

## What it is

The factory's CI runs on Linux only. A Windows runner costs $0.010 a minute,
and a Linux runner $0.006 (https://docs.github.com/en/billing/concepts/product-billing/github-actions,
read 2026-11-29 by the review). The change is one `windows-latest` job that
runs `./tools/Invoke-SfTests.ps1`, and that `CI result` needs. The owner
decides the spend (docs/owner-actions.md).

The action is pinned by its full commit SHA, and the `CI result` gate test
reads the new job.

## What it must prove

- `CI result` needs the Windows job: the CI result test fails when the job
  is not in its `needs`.
- One pull request shows the Windows job passed on its head commit.
- The minutes of one run are measured and written in this item.

Found again by SF-SECURITY-REVIEW-1 (SR-07), 2026-11-29: CI tests on Linux only, and `HttpListener` has another implementation on Windows. The review's own full run on Windows 11 passed in 736 seconds (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
