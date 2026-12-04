# SF-PRIORITY-1: the owner's priority decides which ready item a builder takes next

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 2: flows | 30 | **SF-PRIORITY-1** | **The owner cannot yet say which item goes first** |

## What it is

Design section 4b. A label on the job ticket: `priority:top`, `priority:high`,
`priority:normal` (the default), `priority:low`. A feature's priority applies
to all its parts. The order a builder takes ready items:

1. Fixed first, always: the fix for a red main, then security Highs.
2. The owner's priority: Top, High, Normal, Low.
3. Within one priority: parts of a feature in the version being worked on;
   then items of that version and items with no version; then items of later
   versions; oldest first.
4. A share for later versions: a setting, default 1 builder slot, 0 turns it
   off.

Priority changes only the order of building, never a gate, a merge in the
wrong version, or a version limit.

## What it must prove

- One Pester test for each level of the order, with data that can disagree
  (two items of one priority with different ages and versions).
- Priority never moves anything above a red-main fix or a security High.
- A Top item of a later version is built, and does not merge before its
  version.
- The later-version share: with the setting at 1, one slot takes a later
  item; at 0, none does.
- Every change of priority shows in Activity with who made it.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

Design section 4b changed. This item still builds the order in which a
builder takes the ready jobs. Three things are new for it:

- The decider proposes the priority, and the owner can change it
  (SF-PRIORITY-DECIDER-1). This item reads the label and does not ask who
  wrote it.
- No priority is a default. A job ticket with no priority label, or with
  more than one, has a priority that is Not known, and the job waits for the
  owner. This item must prove that with a test for each case.
- "Fixed first, always" is a rule of the coordinator from facts on GitHub.
  No priority label puts a job into that level or takes one out.
