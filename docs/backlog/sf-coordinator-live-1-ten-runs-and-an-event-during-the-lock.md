# SF-COORDINATOR-LIVE-1: ten pairs of coordinator runs in a row act once each, and an event during the lock is acted on

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1. Kind: sandbox run.

> **Open board** | Stage 2: flows | 15 | **SF-COORDINATOR-LIVE-1** | **One pair of coordinator runs acted once in factory-sandbox; ten in a row, and an event during the lock, are not measured** |

## What it is

SF-COORDINATOR-1 measured one pair of coordinator runs started at the same
moment in `factory-sandbox`: they acted once (2026-11-29). Its "What it must
prove" also asked for ten pairs in a row, and for an event that arrives while
the lock is held, which the winner must act on.

## What it must prove

- Ten pairs of runs in a row on fresh job tickets: each pair writes one start
  record and one set of labels, and the loser writes nothing.
- A label change on a job while a run holds the lock: the winner, or its next
  claim round, acts on it in the same run.
- Each result with its date in the Done section.
