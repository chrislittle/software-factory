# SF-GUARD-VERSION-NONE-1: the guard gives its own refusal for an item with a version while no version is in work

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-2. Kind: code.

> **Open board** | Open work | 30 | **SF-GUARD-VERSION-NONE-1** | **An item with a version waits as Not known while no version is in work; it needs its own refusal sentence** |

## What it is

Since SF-MERGE-PROOF-2, `versionInWork` in the settings file is null when no
version is in work (design section 8). Then only items with no version may
merge. The merge proof gives such an item as `hasVersion: true` with
`versionInWork: null`.

The guard (`Get-SfVersionFinding`) was written before this decision. It reads
a null `versionInWork` as a value it could not read. So it refuses the merge
as Not known: "Version: Not known. The guard could not read the item version
or the version in work." The merge stops, which is safe. But the sentence is
false: the guard did read both, and the job waits for the owner as Not known.

The fix is a new refusal of the guard, with its own sentence, for example:
"Version: the item is for version 1.2.0, and no version is in work." The
outcome is `refused`, not `notKnown`. A refusal of the guard changes, so the
branch gets the security pass and the owner's branch scan (AGENTS.md
section 5).

## What it must prove

- A Pester test in `tests/unit/Guard.Tests.ps1`: a proof with `hasVersion:
  true`, an `itemVersion` and a null `versionInWork` is refused with the new
  sentence and the outcome `refused`.
- The case `the version in work is not readable` in the guard tests is
  rewritten to the new rule, with a comment that says why.
- `tests/unit/MergeProof.Tests.ps1` (the case with `InWork = $null`) expects
  `version:refused`.
- A mutation check: the new branch removed, and the test fails.
