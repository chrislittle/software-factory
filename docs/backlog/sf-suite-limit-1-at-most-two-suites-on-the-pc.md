# SF-SUITE-LIMIT-1: at most 2 full suites run at once on the owner's PC

**OPEN.** Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Stage 1: pieces | 15 | **SF-SUITE-LIMIT-1** | **Nothing stops a third PC builder from running the full suite while two already run** |

## What it is

Design section 7: the PC builders share a limit of 4, and each runs the full
suite on the PC. At most 2 suites run at once. SF-REGISTRY-1 enforces the
limit of 4 PC builders in routing (`Select-SfWorkType`). The limit of 2 suites
is only words in the limit's reason in the registry sample. No code reads it,
so a third builder can start its suite while two run, and each suite on the PC
takes longer.

The suite runs inside a builder's own work, after routing chose the builder.
So this limit belongs to the PC builder's start or run script, not to
routing. It needs a field in the registry (schema `work-types`) or in the
settings file for the number of suites, and a way for builders on one PC to
take a place and release it.

## What it must prove

- The number of suites at once is data with a schema, with a default of 2.
- A test: with 2 suites running, a third builder waits before its suite, and
  starts it when one ends.
- A builder that stops in the middle releases its place (a kill test).
