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

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", now holds the design for this
item. Read it first. It adds these points, and each one is this item's to
build:

- The kind of a release (Patch, Minor, Major) follows the table in design
  section 15, The version number.
- The change log is `CHANGELOG.md`. Each entry has the kind, one line for
  each item, "After the update" and "Security" (design section 15, What a
  release holds).
- The pin is two fields: `factoryVersion` and `factoryCommit`. One schema
  change of `target-settings` adds both. SF-FACTORY-PIN-1 needs the same
  change: the item that is built first makes it for both.
- The owner starts a release. The factory makes none by itself.

Not this item's: the release record (SF-RELEASE-RECORD-1), the check of the
pin at the start of a run (SF-FACTORY-VERSION-CHECK-1), the question in the
app (SF-FACTORY-VERSION-QUESTION-1) and the update job
(SF-FACTORY-UPDATE-JOB-1).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 4 (blocks sharing): one merge to the factory's `main` reaches every target with a cloud scheduled task coordinator at once. The coordinator prompt imports the module from the default branch (step 4); the version is 0.1.0, with no tag.
