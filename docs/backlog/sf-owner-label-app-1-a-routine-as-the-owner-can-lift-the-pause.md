# SF-OWNER-LABEL-APP-1: decide whether a label write through a GitHub App on an owner's account counts as the owner's

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-2. Kind: decision and code.

> **Open board** | Waiting on the owner | 12 | **SF-OWNER-LABEL-APP-1** | **A Claude Code routine that acts with your account can lift the pause or the release stop; decide if that counts** |

## What it is

Since SF-MERGE-PROOF-2, the labels `factory:paused` and
`factory:release-stop` on the control issue count only when an owner set
them (design section 4, The control issue). The merge proof reads the actor
of each `labeled` and `unlabeled` issue event, and compares its login with
`owners` in the settings file.

A Claude Code routine acts with the owner's GitHub account: a routine's
comment carries the owner's login, with `performed_via_github_app: claude`
(measured 2026-11-29 in `factory-sandbox`, design section 5). If a routine's
label write carries the owner's login too, the merge proof counts it as the
owner's. Then a routine, or a model in it, can remove the release stop, and
the factory merges during a release. Whether a routine's label event carries
the owner's login is not measured; a label write from a routine is not
measured at all (design section 5).

The issue events carry `performed_via_github_app` (measured: null for the
owner's own writes in `factory-sandbox`, issue 8). So the merge proof can
count only an owner's write that no GitHub App made.

The owner's app (the control panel) also needs a way to set these labels.
If its writes go through a GitHub App, that rule would refuse them too.

## Options

1. Count only an owner's write with no GitHub App (recommended for the
   release stop and the pause: a routine can still set a label, which the
   merge proof then reads as Not known, and a Not known stops merges).
2. Count any write with an owner's login, as SF-MERGE-PROOF-2 does now.

## What it must prove

- The owner's answer, in this file and in `docs/design.md` section 4.
- A sandbox measurement: the issue event of a label that a routine sets
  shows its actor and its `performed_via_github_app`.
- For option 1: a Pester test in `tests/unit/MergeProof.Tests.ps1` where an
  owner's login with `performed_via_github_app: claude` removes the release
  stop, and the proof gives null; and a mutation check.
