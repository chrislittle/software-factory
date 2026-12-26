# SF-DECIDER-SANDBOX-1: no sandbox run has sorted a new job with the decider's answer

**OPEN.** Filed 2026-12-14 by SF-DECIDER-1. Kind: probe.

> **Open board** | Stage 2: flows | 53 | **SF-DECIDER-SANDBOX-1** | **No sandbox run yet: a new job asked the decider, waited, and got its job facts from the answer** |

## What is wrong

SF-DECIDER-1 proved the reader of the decider's answer and the wait while
the decider runs with unit tests and the model of GitHub in
`tests/unit/Coordinator.Tests.ps1`. No run in `factory-sandbox` has shown
it on GitHub.

## What it must prove

In `factory-sandbox`, after SF-DECIDER-FIRE-1, SF-DECIDER-PROMPT-1 and
SF-DECIDER-SOURCE-1:

- A new job at To sort: the coordinator posts the question record and
  starts the decider; while the decider runs, the job does not wait for the
  owner.
- The decider's answer comment comes from the decider identity; the
  coordinator writes the job fact labels from it.
- The intake answer eligible moves the job to Ready with no person's label
  (SF-INTAKE-READY-1). An item that needs an act by hand gets the answer not
  for the factory, and the job waits for the owner with that reason.
- What "done" means, the sandbox run of SF-DONE-MEANS-1 and
  SF-DONE-MEANS-INTAKE-1: the job ticket shows the sentences of the decider,
  the start record of the reviewer holds them, and the review report names
  them.
- An answer comment whose data holds an `@` name and an issue number: GitHub
  shows no mention and no reference from it. The run also notes what the
  documentation of GitHub says about this, with the date. The factory
  refuses such text in a sentence, and no page is cited for it yet.
- A comment in the same form from the owner's account does not count.
- A decider that does not answer: after 30 minutes the job waits for the
  owner, with the reason.
- The run is written here, with the date, the issue numbers and the spend.
