# SF-APP-VERSIONS-DATA-1: the app shows the released versions, the plan of versions and the release checks

**OPEN.** Filed 2026-11-29 by SF-APP-MOCKUP-1. Kind: code.

> **Open board** | Open work | 40 | **SF-APP-VERSIONS-DATA-1** | **The page Releases shows the version in work only: the app snapshot holds no tags, no plan and no release checks** |

## What it is

SF-APP-MOCKUP-1 built the Versions and Releases screens of the approved
mock-up. The app snapshot (schema `app-snapshot`) holds the version in work
from the settings file, and the release steps after step 6. It holds no
tags of the target, no plan of versions (design section 8), no item counts
of a version, and no record of the five checks before the Release button
(design section 9). So the screens show "Not known yet" for:

- the released versions and their dates;
- the planned versions with their Must and May items and their limits;
- the checks before the Release button, and the Release history.

The Release button stays disabled: starting a release is an owner action
that the app does not have (SF-APP-ACTIONS-1).

## What it must prove

- A schema change of `app-snapshot` (schemaVersion bump, sample, entry in
  `docs/schema-changes.md`) carries the tags, the plan and the check
  results, read in `src/SoftwareFactory/Private/external/`.
- node tests drive the two screens with the new sample; a read that failed
  is Not known, never an empty list.
- `Start-SfApp` against `factory-sandbox` shows the sandbox's tags.

## Added 2026-12-31 (SF-APP-DESIGN-A-1)

The page Releases no longer shows the parts that could only say "Not known yet".
This item adds them with their data: the released versions, the plan of versions
and the checks before a release.
