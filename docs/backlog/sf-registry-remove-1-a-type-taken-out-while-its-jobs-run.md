# SF-REGISTRY-REMOVE-1: a work type removed from the registry while its jobs run stops all routing

**OPEN.** Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Stage 1: pieces | 17 | **SF-REGISTRY-REMOVE-1** | **If the owner removes a work type from the registry while its jobs run, no new job gets a builder until they finish** |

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
