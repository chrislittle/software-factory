# SF-ARCH-REVIEW-1: an independent architecture review of the whole factory before v1, with every finding fixed or filed

**OPEN.** Filed 2026-11-29 at the owner's request. Kind: review and code.

> **Open board** | Open work | 70 | **SF-ARCH-REVIEW-1** | **Nobody has reviewed the factory as one system before v1** |

## What it is

The owner asked for an architecture review of the whole factory at the end
of the build, run by a separate agent on Fable 5.2 at x-high effort. The
review looks at the factory as its owner, its maintainer and its architect,
who wants to share it with people who have different skills and different
tools (some use Claude, some use only GitHub Copilot).

The review covers seven questions:

1. Fragility: does one failed task or script stop the whole factory?
2. Flows: does the factory poll where an event or webhook would tell it of a
   change? Would one store of record, fed by events, be simpler than many
   separate reads?
3. A flow diagram and a system map: can a novice follow them? How could they
   be simpler for others?
4. Reliability of each part: retry, queue (where needed) and cache.
5. Setup: how easy is it for a novice to install and bootstrap the factory?
6. Operational excellence: is it easy to maintain, extend and change? Do CI
   and the delivery practices follow good practice?
7. Sharing: can people with only some of the tools use it?

Each finding is fixed and tested, or filed as its own item. A design change
goes into docs/design.md first.

## What it must prove

- The review report, with each finding and what happened to it.
- Each fix has its test and mutation check, like any other change.
- A summary page (an HTML artifact) for the owner: architecture, key
  decisions, findings, tests and diagrams.
