# SF-GUARD-MUTATION-CI-1: the guard's mutation checks run only by hand, once, in each builder's session

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-08, the mutation list). Kind: code and CI.

> **Open board** | Open work | 98 | **SF-GUARD-MUTATION-CI-1** | **A later change can make a guard test unable to fail, and nothing finds it until somebody mutates the guard again** |

## What it is

Every refusal of the guard has a mutation check (CLAUDE.md hard rule 12).
Each builder runs those checks by hand, in its own session, and writes the
result in the item's Done section. Nothing runs them again later. So a
later change to a test or to the guard can leave a refusal that no test
holds, and CI stays green.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-08) repeated ten mutation checks of the guard, the merge proof, the merge
command, the REST boundary and the app server, and each was caught. Its
script was about 60 lines. It asks for a short mutation list for the guard
in CI.

## What it must prove

- A tool `tools/Test-SfGuardMutations.ps1` (or a Pester file) with a fixed
  list: each entry names the file, the exact text, its replacement and the
  test file that must fail. The tool fails when a mutation does not apply,
  when it does not parse, or when no test fails.
- The tool restores each file in a `finally`, and works on a copy, never on
  the checked-out tree.
- A CI job that runs it, which `CI result` needs. The run time is measured.
- A planted survivor (a mutation that no test catches) makes the tool fail.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 14 (later): no cache, and the same reads again in each run; two writers of the status comment; CI does not run the guard's mutation list; `Get-SfNextStep` has 587 lines.
