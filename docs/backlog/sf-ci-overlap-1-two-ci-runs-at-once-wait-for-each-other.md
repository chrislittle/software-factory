# SF-CI-OVERLAP-1: two CI runs at the same time wait for each other

**OPEN.** Filed 2026-12-28 by SF-CI-FAST-TIMES-1. Kind: CI, measurement.

> **Open board** | Open work | 160 | **SF-CI-OVERLAP-1** | **Two CI runs at the same time need more jobs than GitHub gives at once, so the second run can take more than 5 minutes** |

## What it is

A CI run has 15 jobs at once since SF-CI-FAST-TIMES-1, and it had 9. A Free
account has 20 jobs at once (https://docs.github.com/en/actions/reference/limits,
read 2026-12-28).

The facts, read at GitHub on 2026-12-28:

- In 18 runs of 2026-12-25, the most jobs at once was exactly 20. Jobs waited up to
  272 s for a place.
- 35 of the last 60 runs overlapped another run. None of the last 19 did.

So the second of two runs gets about 5 places at first. The review estimates 7 to
8 minutes for it. That is not measured.

## Possible ways (nothing is decided)

- **Do nothing.** One session that merges one pull request after another has no
  overlap.
- **Less total work in the tests,** so that fewer shares reach the target. The
  heaviest files are the coordinator tests and the tests of the test tools.
- **An account with more jobs at once.** It costs money, so the owner decides.

## What it must prove

- The time of two runs that overlap, from start to `CI result`, measured from
  real runs. No run is started by hand for it.
- The way that is chosen, with its reason.
- Each test still runs, and no assertion is weaker.
