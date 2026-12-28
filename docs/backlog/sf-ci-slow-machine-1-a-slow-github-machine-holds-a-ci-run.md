# SF-CI-SLOW-MACHINE-1: a slow GitHub machine holds a CI run for 25 minutes

**OPEN.** Filed 2026-12-26 by SF-CI-FAST-TIMES-1. Kind: CI, design.

> **Open board** | Open work | 159 | **SF-CI-SLOW-MACHINE-1** | **One slow GitHub machine made a CI run take 24.8 minutes, and nothing handles it while the run is on** |

## What it is

SF-CI-FAST-TIMES-1 keeps a slow machine out of the plan of the shares. It does
nothing for the run that has the slow machine.

The facts, from run 51995134978 on 2026-12-26:

- The run took 24.8 minutes from its start to `CI result`, and it passed. The
  other five runs of that day took 4.9 to 7.2 minutes.
- One job of ten was slow: "Gates and tests on Windows (3 of 4)". Its tests
  step took 1330 s, and 155 to 257 s in the other runs. Each test was about 6
  times slower.
- The set-up before the tests was slow too: the modules took 82 s, and 15 to
  22 s for that share in the other runs. So a job can see it before the first test.
- The whole job took 24.3 minutes, and the limit of a job is 30 minutes.

What no change may do:

- **The limit of 30 minutes must not become lower.** With a lower limit this
  run would have been red, and nothing was wrong with the commit.
- **Nobody starts, re-runs or cancels a run by hand** (AGENTS.md section 8).
- A slow machine is not a failed test. A run must not say that it is.
- A share that did not run all its tests must not count as passed.

How often a machine is that slow is not known: this is 1 job of 48. In the 64 jobs
of eight later runs (2026-12-26 to 2026-12-28) the slowest was at 1.76 times the
usual time. The 7 shares of SF-CI-FAST-TIMES-1 have room for that, and not for 6
times.

## Possible ways (nothing is decided)

- **Do nothing, and say it.** The job writes a warning that its machine is
  slow. Risk: the run still takes 25 minutes, and a slower machine passes the
  30 minutes and makes the run red.
- **More, smaller shares.** A slow machine then has less work. Risk: each job
  more takes a place from another pull request, and has its own set-up. More
  jobs also meet a slow machine more often.
- **A share looks at its machine first, and gives its work to a spare job.**
  Risk: `CI result` must then know which of two jobs to believe, so a share can
  be lost or counted two times. The check itself can be wrong.
- **Each share runs two times, and the first that ends counts.** Risk: twice
  the jobs, and GitHub limits the jobs at once. A test that fails only
  sometimes could hide behind the other copy.
- **A workflow runs a slow job again by itself.** Risk: it needs a token that
  can write to Actions, so it is a security question. It must also be sure that
  a failed test never gets a second try. Whether GitHub can run one job again
  while the run is on is not verified.
- **A larger or an own runner.** Risk: it costs money, so the owner decides.

## What it must prove

- How often a machine is slow, from the logs of many runs, before anything is
  built. `tools/Update-SfTestTimings.ps1 -RunPath` names such jobs.
- The way that is chosen, with its reason, in `docs/design.md`.
- A run with a slow machine, made in a test or in the sandbox, ends sooner than
  it does today, or the item says that nothing is worth its risk.
- A failed test on a slow machine still makes `CI result` fail.
- Each test still runs, and a share that is lost still makes `CI result` fail.
- The 30 minute limit of a job is not lower.
