# SF-TRUST-CROSS-FAMILY-READ-1: a GitHub Copilot model of another family reads all the factory's trust code once

**OPEN.** Filed 2026-12-10 by SF-OWNER-DECISIONS-1. Kind: review.

> **Open board** | Stage 1: pieces | 15 | **SF-TRUST-CROSS-FAMILY-READ-1** | **No model of another family than Claude has read the factory's trust code from start to end** |

## What it is

The owner decided on 2026-12-10 that the factory pays no person to read
the trust code (SF-HUMAN-SECURITY-READ-1). In its place, a GitHub Copilot
model of another family than Claude reads every file on that item's list
once, from start to end.

The reader gets the files, `docs/design.md` and the security-review skill,
and nothing from the factory's own reviews. It is told to assume the code
is wrong, and to look for a way to merge a commit that nothing proved.

## What it must prove

- The report in `docs/reviews/`, with the model name, the tool and the
  date.
- Each finding is fixed with a test, or filed as its own item, in the same
  pull request or the next.
- The report says which files the reader read in full. A file that it did
  not read is listed as Not known, never as clean.
