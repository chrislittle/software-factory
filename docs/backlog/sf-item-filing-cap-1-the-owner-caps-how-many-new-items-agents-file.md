# SF-ITEM-FILING-CAP-1: the owner caps how many new items agents file, and the factory tells a defect from a note

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1, at the owner's direction. Kind: design and code.

> **Open board** | Open work | 129 | **SF-ITEM-FILING-CAP-1** | **Agents can file any number of new backlog items, and a note gets the same item as a defect** |

## What is wrong

The rule of AGENTS.md section 3 is that every gap an agent finds becomes
its own item file. Nothing limits how many items one job, one review or
one day can file. Nothing in an item says whether it is a defect (the
factory or the target does a wrong thing) or a note (a fact worth
knowing, with no wrong behaviour). So a large number of small notes can
fill the backlog beside the defects, and the owner cannot tell them apart.

SF-BUILDER-HOST-1 itself filed many items in one branch.

## What it must prove

- The design first: the settings file holds the cap that the owner sets
  (for example, new items for each job, and new items for each day), and
  the design says what happens to a gap past the cap.
- An item says its kind: defect or note. The words follow the review-rules
  skill: a must-fix is a defect, and a note is a note.
- A defect is never dropped by the cap. Past the cap, a defect makes the
  job wait for the owner, with a reason that names the cap.
- The design says where a note past the cap goes, so that it is still
  tracked. AGENTS.md section 3 changes in the same pull request, because
  today it says that every gap is its own item file.
- The board shows the kind of each open item.
- The schema change, if the settings file gets a field, bumps
  `schemaVersion` with an entry in `docs/schema-changes.md`, a sample and a
  test.
- Pester tests and a mutation check for each rule. A count of new items
  that could not be read is Not known, never zero.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 12 (should fix): the documents are too large and behind `main`. The design has 81,806 words; `docs/architecture.md:136` says 10 cmdlets (18 are exported); lines 341-344 say schema versions 4, 2 and 4 (9, 3 and 5 are true); line 459 says `actions: read` (it is write); `README.md:314` and `docs/agent-guide.md:204` say settings version 4 (9 is true); design section 11 says the owner approves in the app (lines 5068-5070), and the app only pauses; the pictures date from 2026-11-29. Agents filed 155 items after 2026-12-02 and closed 37.
