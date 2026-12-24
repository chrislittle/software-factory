# SF-DECIDER-NO-ANSWER-RUN-1: on the GitHub Actions host, no run sees that the decider did not answer

**OPEN.** Filed 2026-12-24 by SF-DECIDER-FIRE-1. Kind: design and code.

> **Open board** | Open work | 93 | **SF-DECIDER-NO-ANSWER-RUN-1** | **On the GitHub Actions host, a job that the decider never answers stays at To sort until something else starts a run** |

## What is wrong

Design section 6, How the coordinator asks the decider. The coordinator
asks the decider, and the job waits 30 minutes for the answer. The next run
after that makes the job wait for the owner.

On the GitHub Actions host, a run starts from an event, a finished CI run or
a dispatch. The bootstrap writes no schedule (design section 14.5). When the
decider's run fails, or never starts, no comment comes. So no event comes
from the job ticket. If nothing else happens in the target, the job stays at
To sort, and the status comment says that the job waits for the answer. The
owner sees no wait.

On the cloud scheduled task host, the hourly run sees it.

## What to build

One of these, decided in the design first:

- The decider workflow writes a not-sure answer when its model fails
  (`New-SfDeciderAnswerComment -NotSureCause`), in a step that runs after a
  failure. That comment starts the coordinator. A run that never starts is
  not covered.
- The coordinator workflow starts after a finished run of the decider
  workflow (`workflow_run`), as it does after CI. Read GitHub's page for
  which token's runs give that event.
- A schedule in the coordinator workflow. It uses GitHub Actions minutes on
  a private target.

## What it must prove

- Design section 14.5 or section 6 first: which run sees that no answer
  came, with the source of each GitHub fact.
- A test of the chosen part: a decider run that fails leads to a coordinator
  run that makes the job wait for the owner, with the reason.
- A sandbox run where the decider's run fails: the job waits for the owner
  with no act of a person.
