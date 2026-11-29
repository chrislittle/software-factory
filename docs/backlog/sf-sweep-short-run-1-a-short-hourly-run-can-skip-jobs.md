# SF-SWEEP-SHORT-RUN-1: an hourly run that reaches fewer than 10 jobs can leave a job unreached for longer than the bound

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-EVENTS-1. Kind: code.

> **Open board** | Open work | 89 | **SF-SWEEP-SHORT-RUN-1** | **When an hourly run reaches fewer than 10 jobs, some jobs wait longer than the bound for their next hourly step** |

## What it is

SF-COORDINATOR-EVENTS-1 made the hourly run start at a place that moves 10
jobs each hour (design section 5, `Get-SfSweepOrder`). The bound holds when
every hourly run reaches at least 10 jobs. A run that reaches its time limit
first (420 seconds) leaves the rest of its 10 for a later cycle. The same
place comes back only after (count of jobs / 10) hours, and if the jobs at
the start of that place are slow each time, the same jobs are left again.
Nothing is stored, so the next run cannot start where the last one stopped.

Ways to close it, for the build session to choose:

- keep the place where the last hourly run stopped on GitHub (for example in
  the coordinator's run record of SF-COORDINATOR-HEARTBEAT-1);
- or measure the time a job takes and make the stride the count the run is
  sure to reach.

## What it must prove

- A Pester test: 40 jobs, hourly runs where the jobs at one place always
  take the run's time; every job is still reached within a bounded count of
  runs, with a mutation.
- `docs/design.md` section 5 states the bound with no condition.
