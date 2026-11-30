# SF-FACTORY-RELEASES-1: the factory has releases by tag, and each target names the release it runs

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code, schema and CI.

> **Open board** | Open work | 80 | **SF-FACTORY-RELEASES-1** | **Every target runs the newest factory commit, so a change to main reaches every target at once** |

## What it is

Design section 14.8 (decided 2026-11-29 from SF-ARCH-REVIEW-1). Today each
routine run clones the factory's default branch, the module version stays
0.1.0, and there is no tag, release or change log.

- A release workflow in the factory: a tag `v<x.y.z>`, a change log entry,
  and the module manifest at the same version.
- `factoryVersion` in the `target-settings` schema, with its `schemaVersion`
  bump and an entry in `docs/schema-changes.md`.
- Each coordinator host runs that release: the routine prompt checks out the
  tag; the GitHub Actions workflow installs that module version.
- The PowerShell Gallery module has the same version (SF-GALLERY-PUBLISH-1).

## What it must prove

- A Pester test: the module manifest version and the newest change log
  entry agree.
- A coordinator run for a settings file with `factoryVersion` 0.2.0 runs
  0.2.0, measured in `factory-sandbox`.
- A settings file with a version that has no tag is refused by name, and
  its jobs wait for the owner.

Found again by SF-SECURITY-REVIEW-1 (SR-05), 2026-11-29: every target runs the newest factory `main` as the owner. The pin is SF-FACTORY-PIN-1, and the approval by a person on the trust paths is SF-TRUST-PATH-APPROVAL-1 (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
