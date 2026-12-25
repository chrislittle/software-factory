# SF-DONE-MEANS-NEW-ITEM-1: the item of a job changes after To sort, and no code asks what "done" means for the new item

**OPEN.** Filed 2026-12-25 by SF-DONE-MEANS-INTAKE-1 (review finding). Kind: design and code.

> **Open board** | Open work | 152 | **SF-DONE-MEANS-NEW-ITEM-1** | **If the title of a job ticket names another item after To sort, the job goes on and its workers get no sentences of what "done" means** |

## What is wrong

Design section 4, What "done" means, A stored answer counts only for its item.
The item of a job is the item ID in the title of its job ticket. If the title
changes to another item after To sort, the job does not go back. The old
sentences do not count, so each worker that starts gets Not known. That is
safe for the sentences. But the decider is not asked about the new item, and
these parts stay from the old item:

- the scope and the complexity labels;
- the answer that the job is for the factory;
- the branch and the pull request, when a builder started already.

SF-DONE-MEANS-ITEM-CHANGE-1 is about another case: the text of the item file
changes and the item stays the same.

A feature that the owner changes to one job after To sort has the same result:
its status comment holds no sentences, and the decider is not asked.

## What it must prove

- The design says first what the coordinator does: the job waits for the owner,
  or it goes back to To sort, and at which states.
- A Pester test in the model of GitHub: the title names another item at Ready,
  Building, Review and CI. No worker starts on facts of the old item.
- A Pester test: a title with other words and the same item ID changes nothing.
- A Pester test: a feature that becomes one job gets its sentences, or waits
  with a reason that says what the owner can do.
- A kill-resume test at each write, with the comment lock and with `-Lock none`.
- A mutation of each rule, caught.
