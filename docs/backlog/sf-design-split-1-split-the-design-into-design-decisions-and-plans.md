# SF-DESIGN-SPLIT-1: the design is split into the decided design, a decision log and the plans

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 12). Kind: docs.

> **Open board** | Open work | 23 | **SF-DESIGN-SPLIT-1** | **The design has 81,806 words, so a reader cannot find what is decided and what is only a plan** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 12) found
that `docs/design.md` has 81,806 words (`main` at c2fc9f2). It grew from
3,256 to 7,395 lines after the freeze commit f74f588. It holds three kinds
of text in one file:

- what is decided and true on `main`;
- the record of each decision, with its date and reason;
- plans for parts that are not built.

A reader, and an agent that must read it in full before a change, cannot
tell the three apart. Some sentences are behind `main` (finding 12 lists
them).

## What to do

- Keep `docs/design.md` for what is decided and true on `main`.
- Move each dated decision record to a decision log, and each plan for a
  part not built to its item file or a plans document.
- Keep each section number that other files cite, or change every citation
  in the same pull request.

## What it must prove

- A unit test: each "design section N" citation in the repository names a
  section that exists.
- `docs/design.md` has no sentence that describes a part as built when its
  item is open.
- The word count of `docs/design.md` is recorded here before and after.
