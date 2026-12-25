# SF-GUARD-REASON-LENGTH-1: a version with very many digits can hide the guard's other reasons from the owner

**OPEN.** Filed 2026-12-25 by SF-CI-RESULT-STEP-1. Kind: code.

> **Open board** | Open work | 150 | **SF-GUARD-REASON-LENGTH-1** | **The guard puts a version of any length into its reason, so a very long one hides the reasons from the owner** |

## What it is

The status comment holds 1000 characters. `Get-SfGuardRefusalWords` keeps the
first whole reasons that fit, and stops at the first one that does not fit.

`Get-SfVersionFinding` puts the item version and the version in work into its
text. Each must have the form `x.y.z` in digits, and nothing limits how many
digits. With a version of 1000 characters, that reason does not fit. The owner
then reads only how many reasons there are, for this one and for each one after
it. A person or a worker would have to write such a version, so the impact is
low: the guard refuses the merge in each case.

SF-CI-RESULT-STEP-1 gave a limit to the other long reasons of the guard.

A possible fix: a version that is too long is Not known, as each other version
that the guard cannot read.

## What it must prove

- A Pester test through the real `Get-SfGuardRefusalWords`, with a version of
  1000 characters and a second reason: the owner reads both reasons.
- A version of an ordinary length keeps its answer and its text.
- A mutation for the limit.
