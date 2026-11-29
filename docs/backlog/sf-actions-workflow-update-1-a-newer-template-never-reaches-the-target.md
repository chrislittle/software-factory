# SF-ACTIONS-WORKFLOW-UPDATE-1: a newer coordinator workflow template never reaches a target that has the workflow

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-BOOTSTRAP-1. Kind: code.

> **Open board** | Stage 1: pieces | 44 | **SF-ACTIONS-WORKFLOW-UPDATE-1** | **A target keeps its first coordinator workflow when a newer factory commit changes the template** |

## What is wrong

SF-ACTIONS-BOOTSTRAP-1 updates the module copy in `.factory/module/` when a
newer factory commit finds an unchanged older copy. It writes the coordinator
workflow `.github/workflows/factory-coordinator.yml` only when the target has
none: a target that has it keeps its text, and Your actions says when that
text is not the template's. So a fix to the template (a new trigger, a new
permission, a new action pin) reaches no target that already runs the
GitHub Actions coordinator, while its module copy moves to the new commit.
The module and the workflow can then disagree.

The bootstrap cannot tell an old template from a workflow the owner changed:
nothing records which template the workflow came from.

## What it must prove

- The bootstrap tells "the template of an older factory commit" from "a
  workflow the owner changed" (for example: the workflow text of the commit
  that `factory-commit.txt` names), with a Pester test for each.
- An unchanged older workflow is updated in the same bootstrap pull request
  as the module copy; a changed one is never written over. Each with a
  mutation check.
