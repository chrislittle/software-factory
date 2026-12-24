# SF-REGISTRY-REMOVE-1: a work type removed from the registry while its jobs run stops all routing

**DONE 2026-12-24.** PR: fix/sf-registry-remove-1-a-removed-type-blocks-no-new-job. Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-REGISTRY-REMOVE-1** | 2026-12-24. **A work type taken out of the registry while its jobs run holds back only the builders on a shared limit** |

## What it is

Routing (`Select-SfWorkType`, SF-REGISTRY-1) counts running jobs against each
builder's limit. When jobs run on a type that the registry no longer holds,
routing cannot know whether they use a shared limit (for example the PC limit
of 4). It answers "Not known", and every job waits for the owner until those
jobs finish. That is safe: no limit is passed. But one removal stops all
routing, also for the Copilot coding agent, which has no shared limit.

Design section 7 says "To stop one: set it to off", and an entry that is off
keeps its limit, so the safe way exists. The fix is one of these:

- The app and the bootstrap never remove an entry that has running jobs.
  They set it to off, and remove it after its jobs finish.
- Routing keeps the last known limit of a removed type until its jobs finish.

## What it must prove

- A test: the owner removes a type with running jobs, and the next job for
  a type with no shared limit still gets its builder.
- A test: the PC limit of 4 is never passed while jobs of a removed PC type
  run.

## Done (2026-12-24)

**The decision** (design section 7, A work type taken out of the registry
while its jobs run). The second fix above needs a store for the old limit,
and the scope freeze lets in no new part. So the factory stores nothing. A
running job on a type that is not a builder in the registry makes only the
free places of a shared limit Not known.

**What was wrong.**

- Routing answered Not known for every job, as this item says.
- The builder room (`Test-SfBuilderRoom`) did not count a job on a removed
  type. A job that had the label of a PC builder started past the limit.
- The PC command (`Invoke-SfPcWorkerRun`) read only the workers of the PC
  entries. In a test with 3 known PC builders and one on a removed type, it
  started one more: 5 builders on the limit of 4.
- The Live view drew free slots for the shared limit.

**What changed.**

- `Get-SfWorkTypeRoom` gives room, full or not-known for one builder. Routing,
  the builder room and the PC command call it.
- A builder with a limit for each job, or a limit of its type alone, still
  gets its jobs.
- On a shared limit with free places, no builder starts. The reason says to
  put the work type back and set it to off, or to let the jobs finish.
- When the known jobs fill the limit, the job waits for a place and not for
  the owner. The reason says "at least 4 run".
- `Get-SfPcWorkerJobPlan` also gives the running builders with a claim and no
  PC entry (`OtherBuilders`), and the command counts them.
- The app shows "Slots in use: Not known" and draws no slots.
- A type that stays in the registry without the role builder counts as
  removed: it has no limit any more.
- A reviewer has no limit (schema work-types). So a removed reviewer type
  holds nothing back, and a removed builder type holds no reviewer back.

**Tests.** `RegistryRemovedType.Tests.ps1` (new), 7 cases in
`PcWorkerStart.Tests.ps1`, 3 coordinator runs in `Coordinator.Tests.ps1`,
`app-removed-type.test.js` (new). One fixture holds the module and the app
to one rule: `tests/fixtures/shared-limit-room.json`. The first item test is
"the next job for a type with no shared limit still gets its builder". The
second is "a claimed worker on a removed PC builder type". One row of
`Registry.Tests.ps1` has the new words of the reason.

**Mutation checks: 26 applied, 26 caught.** M1 the shared limit ignores
removed types; M2 every scope made Not known; M3 an entry that is no builder
counts as known; M4 a count of 0 counts as running; M5 Not known before
full; M6 full one place too late; M7 the exact count said beside a removed
type; M8 and M9 routing passes over Not known, and over full; M10 a limit for
each job made Not known; M11 to M13 the builder room reads Not known as no
room, as room, and full as room; M14 the plan gives no other builders; M15 a
worker with no claim counts; M16 a reviewer counts; M17 the PC's own builders
count twice; M18 the PC command drops the other builders; M19 and M20 it
passes over Not known, and over full; M21 an ended builder counts; J1 to J5
the same rules in the app (removed types ignored, Not known also when full,
every scope, an entry that is no builder, a job of another stage). M21
survived at first. A case with an end record was added, and it is caught.

**Filed.** SF-REGISTRY-REMOVE-2: the PC command does not read or stop a
worker whose type is not in the registry. SF-LIMIT-FIX-ROUND-1: a fix round
starts its builder with no check of the limit.

**Not verified.** No sandbox run. Every proof is a unit test.
