# SF-DECIDER-MAIN-MOVED-1: a merge during a decider run loses the answer

**OPEN.** Filed 2026-12-28 by SF-DECIDER-WORKFLOW-1. Kind: code and design.

> **Open board** | Stage 1: pieces | 72 | **SF-DECIDER-MAIN-MOVED-1** | **When main moves while the decider works, the run posts no answer, and the job waits for the owner after 30 minutes** |

## What is wrong

Each job of the decider workflow refuses a run whose commit is not the head of
main now (`Get-SfDeciderJobStartDecision`). So an old run never gets the App's
key. The price: when a pull request merges after the dispatch and before the
job `post` starts, the run posts nothing. The model can have worked already.
The coordinator starts a question once only, so the job waits for the owner
after 30 minutes. In a target with many merges, this can be frequent.

## What it must prove

- The design says first which run is safe when main moved. One option: the
  coordinator starts the same question again when it finds a run that ended
  with a failure and no answer. Another option: the job `post` accepts a
  commit that is in the history of main and is not older than a fixed time.
- A re-run of an old run still never makes a token. A Pester test and a
  mutation check.
- A Pester test with the model of GitHub: main moves during the run, and the
  job ticket still gets one answer, with no second question.
- The number of model runs for one question keeps a fixed limit.
