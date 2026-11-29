# SF-SETTINGS-5: the role choices moved from the settings file to the work-type registry, and three design lines still say otherwise

**OPEN.** Filed 2026-11-28 by SF-SETTINGS-1. Kind: design and code.

> **Open board** | Open work | 53 | **SF-SETTINGS-5** | **The guard still has its own risky-path matcher and trusted-source shapes, and nothing joins the registry's role choices to the settings file** |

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

- `Get-SfCoordinatorSettingsProblem -Coordinator` takes the registry's own
  names for the coordinator work types (`routines-coordinator`,
  `azure-functions-coordinator`), so the factory has one vocabulary. The
  names were given by the coordinating session from the registry branch;
  when that branch lands, a test reads them from the registry's sample and
  fails if they differ.

**The guard side** (`feat/sf-guard-1-the-guard`, not on `main` when this was
written). `Test-SfRiskyPath` is the one risky-path classifier for the whole
factory, and the settings file holds the trusted sources. The guard branch
still differs in three ways. Its next fix round aligns it to this file:

- it matches risky paths with its own `-like` matcher; it must call
  `Test-SfRiskyPath` with the settings that `Read-SfTargetSettings` gave
  back;
- it takes the trusted sources from the merge-proof writer, not from the
  settings file;
- its trusted-source shape differs: `account` where this file has `login`,
  the kinds `security-reviewer` and `layer2-scan` where this file has
  `securityReviewer` and `layer2ScanRecord`, and no `performedViaGitHubApp`.
  A routine's comment carries the owner's GitHub user with
  `performed_via_github_app` "claude" (measured, design section 5), so a
  check by login alone also counts the owner's own comments made by hand.

If SF-ROLE-CHOICE-1 lands and covers the role points, close those points
here as its duplicate; the guard side stays until the guard reads this file.

## What it must prove

- `docs/design.md` names one place for the role choices, in design rules 9
  and 10, section 3a and section 9, with no sentence left that says the
  settings file chooses a tool.
- A Pester test, with the boundary mocked: the coordinator reads its own
  choice from the registry and passes it to `Get-SfCoordinatorSettingsProblem`;
  a missing lock issue for the routine coordinator makes the target's jobs
  wait for the owner, with the sentence the function gives. A mutation for
  each.
- A test reads the registry's coordinator work-type names from its sample
  and finds each one in the set `Get-SfCoordinatorSettingsProblem` takes.
- The guard calls `Test-SfRiskyPath` (no `-like` matcher of its own is left)
  and reads `trustedSources` from the settings file, with this file's
  field names and kinds, and checks `performedViaGitHubApp`. Tests and a
  mutation for each, in the guard's branch.
