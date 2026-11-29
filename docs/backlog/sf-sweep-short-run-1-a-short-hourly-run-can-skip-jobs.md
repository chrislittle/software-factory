# SF-SWEEP-SHORT-RUN-1: the hourly run has no bound on when it reaches a job when the count of jobs changes or a run reaches fewer than 10 jobs

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-EVENTS-1. Kind: code.

> **Open board** | Open work | 89 | **SF-SWEEP-SHORT-RUN-1** | **When the count of open jobs changes, or an hourly run reaches fewer than 10 jobs, a job can wait many hourly runs for its next step** |

## What it is

SF-COORDINATOR-EVENTS-1 made the hourly run start at a place that moves 10
jobs each hour (design section 5, `Get-SfSweepOrder`): (hour x 10) modulo
the count of jobs, then round the list in issue order. Its bound, every job
within (count / 10, rounded up) runs, holds only in one case: the count of
jobs does not change, and every hourly run reaches at least 10 jobs. Two
cases have no bound today:

- **The count changes between runs.** Jobs that merge, stop, wait for the
  owner or come back change the count, so the place moves by a different
  amount and the list shifts under it. The independent review simulated it
  on 2026-11-29: one job went 8 runs with no step, and with jobs that left
  and came back, more than 40 runs.
- **A run reaches fewer than 10 jobs.** A run that reaches its time limit
  first (420 seconds) leaves the rest of its 10. The same place comes back
  only after (count / 10) hours, and if the jobs there are slow each time,
  the same jobs are left again.

An event still steps its own job at once; this is only the hourly backstop.

Ways to close it, for the build session to choose:

- **Keep the place on GitHub.** The hourly run writes the issue number where
  it stopped (for example in the coordinator's run record of
  SF-COORDINATOR-HEARTBEAT-1), and the next run starts at the first job
  above that number. The bound is then (count / 10) runs whatever the count
  does, at the cost of one write each hour.
- **A stateless order keyed on issue numbers, not on places in the list.**
  The run starts at the first job whose issue number is at or above
  (hour x 10) modulo (the highest issue number + 1), and goes up the numbers.
  A job that leaves or comes back does not move the others, and a run that
  reaches 10 jobs always reaches the next 10 issue numbers above its start.
  So every job is reached within (highest issue number / 10, rounded up)
  hourly runs, whatever the count does. The cost: the bound grows with the
  history of the repository, not with the open jobs (1000 issues give 100
  hours). It still needs each run to reach 10 jobs.
- Measure the time a job takes, and make the stride the count the run is
  sure to reach (only for the second case).

## What it must prove

- A Pester test: 40 jobs, and between hourly runs jobs leave and come back
  (the count goes between 30 and 45); every job is reached within the bound
  that `docs/design.md` states, with a mutation.
- A Pester test: 40 jobs, hourly runs where the jobs at one place always
  take the run's time; every job is still reached within a bounded count of
  runs, with a mutation.
- `docs/design.md` section 5 states the bound with no condition, or with
  only the condition the chosen way keeps.
