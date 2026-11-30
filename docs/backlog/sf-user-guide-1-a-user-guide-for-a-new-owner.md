# SF-USER-GUIDE-1: a new owner has a user guide that goes past the quick start

**OPEN.** Filed 2026-11-29 by SF-README-REVIEW-1 at the owner's request. Kind: documents.

> **Open board** | Open work | 95 | **SF-USER-GUIDE-1** | **A new owner has only the README quick start, and no guide for daily work with the factory** |

## What it is

README.md holds a quick start of at most 12 lines and a short description
of each kind of team. A new owner also needs to know how to do daily work:

- how to write a backlog item file that the factory can take;
- how to read the control panel, each screen and each state;
- what to do for each line of Your actions;
- how to merge a job with the merge command, and what each refusal of the
  guard means;
- how to pause the factory, and how to remove the pause.

The guide is in ASD-STE100 with real terms only (CLAUDE.md hard rule 9). It
states only what is true on `main`. A step that is not built says so, with
its item ID.

README.md names this item under "Coming". Change that line to a link when
this item closes.

## What it must prove

- Each command in the guide matches the real parameters: the guide is read
  by the same checks as `tests/unit/ReadmeQuickStart.Tests.ps1`, or a test
  of its own with a planted defect.
- The gates ProductNames, FactoryWords and NoLiveIdentifiers read the guide.
- A reader who did not build the factory follows the guide in a sandbox
  repository, and the result goes into the Done section.
