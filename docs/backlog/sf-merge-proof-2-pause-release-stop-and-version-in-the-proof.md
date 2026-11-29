# SF-MERGE-PROOF-2: the pause, the release stop, the version and the layer-2 answer get a home, and the merge proof reads them

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-1. Kind: code.

> **Open board** | Stage 1: pieces | 13 | **SF-MERGE-PROOF-2** | **The merge proof gives Not known for the pause, the release stop, the version and the layer-2 answer, so the guard refuses every merge** |

## What it is

SF-MERGE-PROOF-1 built the merge proof writer (`New-SfMergeProof`) and its
GitHub reads (`Read-SfMergeProofAnswer`). Four fields of the proof have no
home on GitHub yet, so the writer gives null for each, and the guard refuses
every merge as Not known:

- `factoryPaused`: where the owner's pause lives, and who may set it;
- `mergingStoppedForRelease`: where the stop between the release security
  scan and the Release press lives (design section 5, Merging);
- `version`: the item's version line and the version being worked on
  (design section 8, SF-VERSIONS-1);
- `layer2ScanNeeded`: the decider's intake answer (SF-DECIDER-1).

Decide each home in `docs/design.md` first. A home that anybody with write
access can set (a label, a comment) is a forged signal unless its writer is
checked (the security-review skill): say who may set it, and how the reader
checks that.

## What it must prove

- `docs/design.md` names the home of each of the four, and who may set it.
- Pester tests with recorded answers: each field is true or false when its
  read works, and null when its read fails.
- A pause or a release stop set by an account that may not set it does not
  read as set, and does not read as not set: the field is null.
- On the sandbox: a paused factory gives `factoryPaused: true`, and the guard
  refuses with "The factory is paused."
