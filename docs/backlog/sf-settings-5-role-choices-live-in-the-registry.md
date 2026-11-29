# SF-SETTINGS-5: the role choices moved from the settings file to the work-type registry, and three design lines still say otherwise

**OPEN.** Filed 2026-11-28 by SF-SETTINGS-1. Kind: design and code.

> **Open board** | Open work | 53 | **SF-SETTINGS-5** | **The design still says the settings file chooses tools for roles, and nothing yet joins the registry's coordinator choice to the settings check** |

## What it is

The coordinating session decided (SF-SETTINGS-1 fix round) that which tool
fills each role is decided in one place: the work-type registry (design
section 7). `target-settings` v1 therefore has no `roles` field. SF-ROLE-CHOICE-1
is filed on the registry branch (`feat/sf-registry-1-work-types`) for the same
overlap; that branch was not on `main` when this item was filed. This item
points at it, and holds what is left on this side:

- `docs/design.md` design rule 9, design rule 10 and section 3a still say
  that "the registry and the settings file" choose the tool for each role.
  SF-SETTINGS-1 changed only section 9. The three lines change when the
  registry's role entries land, so the two branches do not edit them twice.
- `Get-SfCoordinatorSettingsProblem` checks the coordinator settings (the lock
  issue, the Azure region) against a coordinator choice that the caller
  passes. Nothing yet reads that choice from the registry and calls it.

If SF-ROLE-CHOICE-1 lands and covers both points, close this item as a
duplicate of it.

## What it must prove

- `docs/design.md` names one place for the role choices, in design rules 9
  and 10, section 3a and section 9, with no sentence left that says the
  settings file chooses a tool.
- A Pester test, with the boundary mocked: the coordinator reads its own
  choice from the registry and passes it to `Get-SfCoordinatorSettingsProblem`;
  a missing lock issue for the routine coordinator makes the target's jobs
  wait for the owner, with the sentence the function gives. A mutation for
  each.
