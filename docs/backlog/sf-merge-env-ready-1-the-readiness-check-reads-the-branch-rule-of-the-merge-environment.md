# SF-MERGE-ENV-READY-1: the readiness check reads the branch rule of the environment factory-merge

**OPEN.** Filed 2026-12-15 by the security pass of SF-MERGE-WORKFLOW-1. Kind: code.

> **Open board** | Stage 1: pieces | 104 | **SF-MERGE-ENV-READY-1** | **The readiness check does not say whether the environment factory-merge lets only the default branch read the merge key** |

## What is wrong

The merge workflow `.github/workflows/factory-merge.yml` reads the key of
the merge GitHub App from the environment `factory-merge` (design section
5, The merge identity). One thing keeps that key from a branch that
changes the workflow file: the environment's deployment branch rule, which
allows the default branch only. No part of the factory reads that rule.
If the owner sets the environment with no branch rule, or with a rule that
allows other branches, a run of a job branch can read the key. The
readiness check (`Test-SfFactoryReady`) still says nothing about it.

The security pass of SF-MERGE-WORKFLOW-1 found this (a Low note). The
Copilot start branch (SF-COPILOT-AGENT-START-NO-PC-1, pull request 124)
adds a read of an environment and its deployment branch policies to the
readiness check. That branch was not on main on 2026-12-15, so this item
reuses its read after it merges, and copies no code before.

## What to build

- One readiness line for the environment `factory-merge` of a target with
  the merge workflow. It reads the environment and its deployment branch
  policies with the read that SF-COPILOT-AGENT-START-NO-PC-1 adds.
- Passed: the environment allows only the default branch.
- Failed: there is no branch rule, a protected-branches rule, or a policy
  for any other branch or tag. The line says what to change, in owner
  words.
- Not known: a read failed, or GitHub gave a shape that the check does not
  know (CLAUDE.md hard rule 13).
- No line when the target has no merge workflow.

## What it must prove

- A test for each answer: only the default branch is Passed; no rule, a
  protected-branches rule, a second branch, a tag, and a pattern each give
  Failed; a failed read gives Not known.
- The check uses the same read as the Copilot start environment line; it
  makes no second read function for the same GitHub path.
- A mutation check for each rule.
- A sandbox measurement: the line says Passed on the sandbox's environment
  `factory-merge` set to the default branch, and Failed after a second
  branch is added (then removed again).
