# SF-COORDINATOR-HEARTBEAT-1: the coordinator writes a record of its runs that the app can judge

**OPEN.** Filed 2026-11-29 by SF-APP-1. Kind: design and code.

> **Open board** | Open work | 33 | **SF-COORDINATOR-HEARTBEAT-1** | **The app cannot tell a quiet coordinator from one that stopped** |

## What it is

Design section 11: Connections shows the health of the coordinator. SF-APP-1
shows the time of the newest status comment, and says "Wrote in the last
hour" or "No write in the last hour". The coordinator writes a status comment
only when a job moves, so a quiet hour can mean that no job moved. It does
not prove that the coordinator stopped.

The coordinator's hourly backstop (design section 5) runs even when no job
moves. A record of each run, written where the app can read it, lets the app
judge the coordinator: the lock issue's last release comment is one place,
already written by each run (design section 5). Which record, and where, is
for this item to decide in `docs/design.md` first.

It needs SF-COORDINATOR-1 first.

**From the architecture review (2026-11-29, SF-ARCH-REVIEW-1, finding
Q1.3).** The hourly backstop is the same routine as the coordinator, so it
stops when the routine stops. A routine belongs to one account, skips runs
after a lost GitHub connection and then turns off, and drops GitHub events
over its hourly limit. The review recommends a heartbeat that does not run
on the coordinator's host: a scheduled GitHub Actions workflow in the target
that compares the newest coordinator write with the jobs that can move, and
sets a problem on the control issue when the coordinator is quiet. Design
rule 3 now names the heartbeat workflow as one that a GitHub-hosted runner
may run, in its own workflow (decided 2026-11-29 from SF-ARCH-REVIEW-1). The recommended shape in `docs/design.md` (The pictures)
shows it.

## What it must prove

- `docs/design.md` sections 5 and 11 name the record, who writes it, and the
  rule the app uses to call the coordinator late.
- node tests drive the rule with a record on time, a late record and a record
  that could not be read (Not known, hard rule 13), each with a mutation.
- In `factory-sandbox`, with the coordinator routine off for more than an
  hour, Connections says that the coordinator is late.
- With the coordinator routine off and a job that can move, the heartbeat
  workflow sets the problem on the control issue within its schedule,
  measured in `factory-sandbox`.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 5 (should fix): a coordinator that stops tells nobody (`Invoke-SfCoordinatorRun.ps1:59-80,118-131`); the GitHub Actions host has no schedule (`factory-coordinator.yml:13-30`).

## Note of 2026-12-30 (SF-PAUSE-WAKE-1)

An event of the control issue now steps every open job when the pause is off.
On the cloud scheduled task host, a write of the factory to that issue can start
the next full run. Do not make a loop: write there only when something changed,
or let the run ignore its own writes.
