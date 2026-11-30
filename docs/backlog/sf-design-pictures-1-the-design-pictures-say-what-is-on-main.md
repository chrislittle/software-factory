# SF-DESIGN-PICTURES-1: the pictures at the top of the design say what is on main today

**OPEN.** Filed 2026-11-29 by SF-README-REVIEW-1. Kind: documents.

> **Open board** | Open work | 96 | **SF-DESIGN-PICTURES-1** | **The job flow picture in the design says the coordinator is on an open branch, but it is on main** |

## What is wrong

`docs/design.md`, "The pictures", says that a solid line is built on `main`
(2026-11-29) and a dotted line is on an open branch. Found by the README
review on 2026-11-29:

- The text under "The job flow, as built" says the coordinator is on an open
  branch and moves a job from Ready to Building only. SF-COORDINATOR-1,
  SF-STEP-INPUT-1 and SF-COORDINATOR-2 are merged: the coordinator is on
  `main`, and it moves a job from Ready to CI and opens the pull request.
- The system map draws the coordinator lines dotted, and names the app as a
  Claude artifact read from a snapshot file. `Start-SfApp` (SF-APP-LOCAL-1)
  serves the app on 127.0.0.1, and the GitHub Actions coordinator
  (SF-ACTIONS-HOST-1) is on `main` too.

README.md was corrected in SF-README-REVIEW-1. The design was not changed
there, because that item changes README.md only.

## What it must prove

- Each line of each picture matches the code on `main`, with the item that
  built it, read in the review of the change.
- The text under each picture says only what is on `main`.
