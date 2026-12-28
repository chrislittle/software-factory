# SF-MERGE-WORKFLOW-ACTIONS-LINE-1: Your actions says that the bootstrap adds a merge workflow that the target already has

**OPEN.** Filed 2026-12-28 by SF-DECIDER-WORKFLOW-1. Kind: code.

> **Open board** | Open work | 108 | **SF-MERGE-WORKFLOW-ACTIONS-LINE-1** | **Each bootstrap run says that it adds the merge workflow and that it merges nothing yet, also when the target has the file and uses it** |

## What is wrong

With the GitHub Actions coordinator on, the bootstrap writes one line in Your
actions for the merge workflow, in every state of the plan
(`BootstrapPlan.ps1`). The line says "The bootstrap adds the merge workflow"
and "It merges nothing until you do action 14". It then tells the owner to set
`factoryMergesByItself` and `mergeCall`.

A target can have the file, the two settings and the merge GitHub App. Then
each of these sentences is false or is done already. The owner can think that
the setup was lost.

The decider workflow had the same fault. SF-DECIDER-WORKFLOW-1 corrected it
there: the sentence for a file that is there says what the target has, and
only what is left to do.

## What it must prove

- A Pester test for each state of the merge workflow plan (add, same,
  differs): the line says that the bootstrap adds the file only when the pull
  request holds it.
- A Pester test: with the file there and the two settings set, Your actions
  names no step that is done. It says nothing about the secret: the bootstrap
  cannot see a secret.
- A Pester test: with the file there and one setting missing, Your actions
  names that setting only, and action 14.
- With a settings file that was not read, the line does not say that a step
  is done (CLAUDE.md hard rule 13).
- The other lines of Your actions about a file that the bootstrap writes are
  read for the same fault, and the item says what was found.
- A mutation check on each rule.
