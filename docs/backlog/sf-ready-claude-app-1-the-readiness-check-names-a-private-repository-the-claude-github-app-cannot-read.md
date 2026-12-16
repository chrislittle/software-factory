# SF-READY-CLAUDE-APP-1: a Claude cloud session fails at start when the Claude GitHub App cannot read a private target, and the readiness check does not say so

**OPEN.** Filed 2026-12-16 by SF-OUTSIDE-FINDINGS-1, from issue 128 of this repository. Kind: code.

> **Open board** | Open work | 132 | **SF-READY-CLAUDE-APP-1** | **A Claude cloud worker on a private target fails at start with no reason when the Claude GitHub App has no access to it** |

## What is wrong

Another session measured on 2026-12-15, in a private repository that is
not a sandbox: a Claude cloud session failed at start, with 0 turns, until
the Claude GitHub App was given access to the repository (issue 128). It
is not measured in the sandbox.

The readiness check (`Test-SfFactoryReady`) has no line for this. An owner
who sets a work type to `anthropic-cloud` on a private target sees the
worker fail and no reason.

## What it must prove

- A readiness line says whether the Claude GitHub App can read the target,
  when a work type of the target runs in `anthropic-cloud`. A read that
  fails is Not known, never a pass.
- A test for each answer, and a mutation check for the line.
- In the sandbox: the line before and after the owner gives the App
  access to a private sandbox repository. Record the read the line uses
  and its source.
