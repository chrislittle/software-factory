# SF-FACTORY-EVALS-1: a small set of test jobs shows if a change makes the factory's work worse

**OPEN.** Filed 2027-01-02 by the owner's request. Kind: design, then code.

> **Open board** | Open work | 166 | **SF-FACTORY-EVALS-1** | **Nothing measures if a new model or a changed prompt makes the builders or the reviewers worse** |

## What is wrong

The unit tests prove the factory's code. They do not prove the work of a model.
When a prompt, an agent file, a skill or a model changes, nobody measures the
result before the change reaches a job. A reviewer that says SHIP on wrong work
is the worst case, because nothing in the job shows it.

SF-REVIEW-BAKEOFF-1 compared reviewers on branches with known defects. It
answers where the reviewers run. It is not repeated after each change, and it
does not measure a builder.

## Where the idea comes from

The owner found an open source add-on for Claude Code that is also named a
software factory. Its README and its evals README were read on 2027-01-02.
Nothing of it was run or installed. As those pages state it:

- Each task is a fixed request with start files, a correct solution and a
  grader. The grader is plain code that checks only the outcome.
- A check proves each grader first, with no model.
- Each task runs more than one time, because results vary.
- A "false approval" is counted: the reviewer passed work that the grader failed.
- Two versions of the factory can run the same tasks, and the judge does not
  know which version is which.

No code of it is needed.

## What to decide first

- **Where the tasks run.** A sandbox repository, with real job tickets, tests
  the whole flow. A builder or a reviewer alone is cheaper, and tests less.
- **When they run.** Not in CI: tests never call GitHub, Azure or Claude. An
  owner action or a command starts them, after a change to a prompt, an agent
  file, a skill or a model.
- **The spend limit.** Each run uses the owner's Claude or GitHub Copilot
  allowance (hard rule 7). The first set is small, for example 3 to 6 tasks. The
  size and the limit are the owner's decision.
- **The first tasks.** Defects that a review missed in this repository are the
  best source, with invented names and data. One task has nothing to fix, and the
  correct result is no change.

This item starts after one real job went from start to merge in the sandbox.

## What it must prove

- Each grader passes the correct solution and fails a wrong one, in a test that
  starts no model.
- A run on the sandbox gives, for each task: passed, failed or Not known, the
  model that did the work, and the number of false approvals. A run that did not
  finish is Not known, never a pass and never a fail.
- A prompt that is made worse on purpose gets a worse result than the prompt on
  main. If it does not, the set measures nothing.
- A run stops at the spend limit, and says which tasks did not run.
- The result never opens the guard and never moves a job (hard rule 12).
