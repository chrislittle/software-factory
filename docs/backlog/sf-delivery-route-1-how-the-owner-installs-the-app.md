# SF-DELIVERY-ROUTE-1: the control panel is not yet an app that a person who does not write code can install

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (section 4 of the review). Kind: owner decision.

> **Open board** | Waiting on the owner | 19 | **SF-DELIVERY-ROUTE-1** | **Choose how the owner installs the control panel: the Gallery module alone, or a signed desktop shell around the same module** |

## What it is

Today the control panel needs PowerShell 7, `gh` and Git, a clone and
commands in a terminal (README, Install). The module is not on the
PowerShell Gallery yet (SF-GALLERY-PUBLISH-1), and it cannot be published as
it stands (SF-MODULE-PACKAGE-1).

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
section 4) compares three routes:

1. A signed PowerShell Gallery module, with the panel from `Start-SfApp`.
2. A small signed Windows desktop shell that loads the same module and
   shows the same page in its own window, with no network port.
3. One compiled program for everything (a rewrite).

It recommends: first close SR-01 to SR-03 and take one job through the
sandbox; then route 2 for the owner's PC, with route 1 as the second
install for CI and other systems; hold route 3. Its facts about the
Microsoft Store, MSIX and winget are from the reviewer's own knowledge, not
read in the review, so each needs its page before a decision.

The delivery route is the owner's decision (design section 12).

## What it must prove

- The owner's decision, written in `docs/design.md` section 14.
- Before route 2 is built, three measurements: the Store accepts a package
  that starts `gh`; what the Gallery install shows on a clean Windows 11 PC
  (SF-INSTALL-CLEAN-PC-1); and whether Smart App Control lets the module's
  scripts run.
