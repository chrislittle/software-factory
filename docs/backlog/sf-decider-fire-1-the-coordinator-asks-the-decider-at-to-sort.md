# SF-DECIDER-FIRE-1: the coordinator does not ask the decider at To sort, so every job with a missing fact waits for the owner

**OPEN.** Filed 2026-12-14 by SF-DECIDER-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 21 | **SF-DECIDER-FIRE-1** | **The coordinator never asks the decider about a new job, so each job with a missing fact waits for the owner** |

## What is wrong

SF-DECIDER-1 built the reader of the decider's answer and the wait while
the decider runs (design section 6, How the coordinator reads the decider's
answer and The question record). Nothing asks the decider yet:

- no step of the step table posts the question record
  (`New-SfDeciderAskRecord`) for a job at To sort with a missing fact;
- nothing starts the decider (the work type of the role decider in the
  registry: a cloud scheduled task first, design section 6).

So every job at To sort with a missing scope or complexity label waits for
the owner at once, as before SF-DECIDER-1.

**A forged question (found in the review of SF-DECIDER-1).** The question
record counts from any coordinator source. A builder can post as those
accounts: the owner's login with the GitHub App `claude`, and
`github-actions[bot]`. So a builder can post a false question record:

- every 29 minutes, to hold a job at To sort with no wait for the owner;
- to clear a wait for the owner that the status comment already shows
  (`Get-SfFactsStep`, the `-OwnerShown` path in
  `src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1`: the step writes
  the status again without the wait).

This is the same trust gap as SF-COORDINATOR-IDENTITY-1: the coordinator
has no identity that a builder cannot post as. SF-DECIDER-1 closes only the
smaller parts: a question for another item, or one changed after it was
made, counts for nothing.

## What it must prove

- Design section 5 first: a new action of the step table at To sort, its
  order with the status write, and what starts the decider.
- The step posts one question record for the job and starts the decider
  once. A kill-resume test (hard rule 3): a stop at each point gives one
  question and one start, never two.
- No question while one less than 30 minutes old is on the job ticket; a
  question again after 30 minutes only by a rule the design names.
- An answer from before the newest question: whether it still counts (for
  example after the item file changed) is decided and tested.
- The 30-minute limit: whether it stays a constant (`Get-SfDeciderAnswerMinutes`)
  or comes from the time limit of the decider's work type
  (SF-WORKER-TIME-LIMIT-1).
- A job that waits for the decider needs a later run: an event, or the
  hourly run (SF-INTAKE-HOURLY-1). The tests show that the job reaches the
  owner when the decider never answers.
- The forged question is closed, or the item names the item that closes
  it (SF-COORDINATOR-IDENTITY-1). A test shows that a question record from
  an account a builder can post as does not hold a job at To sort and does
  not clear a wait for the owner that the status comment shows. Or the
  design names the gap and the item that closes it.
- No unit test fires a cloud scheduled task or calls Claude (hard rules 2
  and 7).
