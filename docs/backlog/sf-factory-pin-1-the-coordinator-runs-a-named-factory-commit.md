# SF-FACTORY-PIN-1: the cloud scheduled task runs the newest factory main on every target, as the owner

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-05, the version pin). Kind: design and code.

> **Open board** | Stage 1: pieces | 95 | **SF-FACTORY-PIN-1** | **One bad merge in the factory reaches every target's coordinator within the hour, with the owner's GitHub identity** |

Added 2026-12-10 (SF-OWNER-DECISIONS-1): this item is one of the four
checks that take the place of a person's approval of a trust path change
(SF-TRUST-PATH-APPROVAL-1). A target runs a release, never the newest
commit of `main`.

## What it is

Each coordinator run on a cloud scheduled task imports the module from the
factory repository's clone, at the newest commit of its default branch
(`src/routines/coordinator.prompt.md`, steps 2 and 4). It then acts on the
target with the owner's GitHub identity. So one bad merge in the factory
reaches every target at its next run, with no tag, no version and no way
back for one target.

The GitHub Actions host is better here: it runs a pinned copy of the module
that enters the target by pull request
(`src/SoftwareFactory/Private/external/FactorySource.ps1`).

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-05) asks for: the prompt checks out one full commit id that the target's
settings name (for example `factoryVersion`), not the branch.
SF-FACTORY-RELEASES-1 holds the release practice. This item is the pin
alone. The deployed prompt is pasted by hand into claude.ai, and no check
compares it with the reviewed file. That check is part of this item.

Added 2026-12-15 (SF-MERGE-WORKFLOW-1): the first step of the merge
workflow allows only the head of the target's default branch
(`Get-SfMergeJobStartDecision`). The design asked it to allow the factory
pin too. A pin names a factory commit, not a target commit, so the step
allows no pin today. When this item adds the pin, it decides whether the
merge job allows another commit, and changes that rule with a test and a
mutation check.

## What it must prove

- The design change in `docs/design.md` first, and a settings schema change
  with its `schemaVersion` bump and its entry in `docs/schema-changes.md`.
- `tests/unit/CoordinatorRoutine.Tests.ps1` fails when the prompt imports
  the module without a checkout of a full commit id from the settings.
- A mutation check of that test.
- One sandbox run: the cloud scheduled task runs the named commit while the
  factory's `main` is at a later commit.

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", now holds the design for the
pin (The pin: how a target names its release). Read it first. It decides:

- The pin is two fields of the settings file: `factoryVersion` (the owner
  reads it) and `factoryCommit` (the hosts run it). One schema change adds
  both. SF-FACTORY-RELEASES-1 needs the same change: the item that is built
  first makes it for both.
- The checkout is one fixed step of the prompt. It reads `factoryCommit`
  from the settings file on the target's default branch, refuses a value
  that is not 40 hexadecimal characters, and checks out that commit.
- The prompt gives its own version to the command, and the module refuses
  a prompt version that it does not know. That is the check of the pasted
  prompt that this item asks for.
- The module then compares the commit that runs with the pin
  (SF-FACTORY-VERSION-CHECK-1).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 4 (blocks sharing): one merge to the factory's `main` reaches every target with a cloud scheduled task coordinator at once. The coordinator prompt imports the module from the default branch (step 4); the version is 0.1.0, with no tag.
