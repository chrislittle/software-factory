# SF-ACTIONS-WORKFLOW-UPDATE-1: a newer coordinator workflow template never reaches a target that has the workflow

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-BOOTSTRAP-1. Kind: code.

> **Open board** | Stage 1: pieces | 89 | **SF-ACTIONS-WORKFLOW-UPDATE-1** | **A target keeps its first coordinator workflow when a newer factory commit changes the template** |

## What is wrong

SF-ACTIONS-BOOTSTRAP-1 updates the module copy in `.factory/module/` when a
newer factory commit finds an unchanged older copy. It writes the coordinator
workflow `.github/workflows/factory-coordinator.yml` only when the target has
none: a target that has it keeps its text, and Your actions says when that
text is not the template's. So a fix to the template (a new trigger, a new
permission, a new action pin) reaches no target that already runs the
GitHub Actions coordinator, while its module copy moves to the new commit.
The module and the workflow can then disagree.
One case matters since SF-STRANGER-RUNS-1: the new template gives the run the
parameter `-CommentBot`, and a module copy older than that item fails on it.
So the workflow is updated only together with a copy that takes it.

The bootstrap cannot tell an old template from a workflow the owner changed:
nothing records which template the workflow came from.

## What it must prove

- The bootstrap tells "the template of an older factory commit" from "a
  workflow the owner changed" (for example: the workflow text of the commit
  that `factory-commit.txt` names), with a Pester test for each.
- An unchanged older workflow is updated in the same bootstrap pull request
  as the module copy; a changed one is never written over. Each with a
  mutation check.

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", says where this item fits:
the coordinator workflow is one part of the update job's one pull request
(SF-FACTORY-UPDATE-JOB-1). The rule stays the one above: an unchanged copy
of the older template gets the new template, and a workflow that the owner
changed is never written over. The same rule holds for the agent
definitions, the rule files and the scripts of the work types.

One thing is still this item's to decide. A factory clone has the older
template, by the commit that `factory-commit.txt` names. A module from the
PowerShell Gallery does not have it.
