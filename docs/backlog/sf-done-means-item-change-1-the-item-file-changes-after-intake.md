# SF-DONE-MEANS-ITEM-CHANGE-1: no code finds an item file that changed after the decider wrote what "done" means

**OPEN.** Filed 2026-12-04 by SF-DONE-MEANS-1. Kind: design and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 107 | **SF-DONE-MEANS-ITEM-CHANGE-1** | **If an item file changes after intake, the sentences of what "done" means stay as they were, and only a reviewer can see it** |

## What is wrong

Design section 4, What "done" means: the first answer of the decider stays.
If the item file changes after intake, the sentences on the job ticket still
say what the old item file asked for. The reviewer template tells the
reviewer to write a finding when a sentence and the item file do not agree.
That is the only check. No code compares them.

## What to build

- Decide in the design first what the factory does when the item file
  changes after intake. The choices: the job waits for the owner, or the
  decider writes the sentences again and the round starts again.
- The status comment records the commit of the item file that the decider
  read (a schema change of `job-status`).
- The coordinator compares that commit with the item file on the default
  branch before it starts a worker.

## What it must prove

- The design change in `docs/design.md` section 4 first.
- The schema change with a `schemaVersion` bump, a sample, an entry in
  `docs/schema-changes.md` and a contract test.
- A Pester test: an item file that changed after intake gives the result
  that the design chose, and no worker starts on the old sentences.
- A Pester test: a failed read of the item file is Not known, and no worker
  starts (CLAUDE.md hard rule 13).
- A mutation check on each rule.
