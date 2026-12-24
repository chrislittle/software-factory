# SF-DECIDER-FIRE-1: the coordinator does not ask the decider at To sort, so every job with a missing fact waits for the owner

**DONE 2026-12-24.** PR: feat/sf-decider-fire-1-ask-at-to-sort. Filed 2026-12-14 by SF-DECIDER-1. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-DECIDER-FIRE-1** | 2026-12-24. **The coordinator asks the decider about a new job, once, when the decider workflow is on** |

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

## Done (2026-12-24)

**What changed.** Design sections 4, 5, 6 and 14 first. At To sort, when a
fact that the decider gives is missing and the decider workflow is on, the
coordinator writes one question record. Then it starts the decider workflow
with one `workflow_dispatch`. Then it writes the status. The job does not
wait for the owner. The new action of the step table is `ask-decider`. The
rules are in `DeciderAsk.ps1`, the GitHub calls in `DeciderGitHub.ps1`, and
the reads in `Read-SfDeciderAsk`.

The registry has the decider workflow as not built (SF-DECIDER-WORKFLOW-1).
So today the coordinator asks nothing, and each such job waits for the owner
as before.

**What was decided** (design section 6, How the coordinator asks the
decider):

- `workflow_dispatch` starts the decider, not a comment. A comment made with
  `GITHUB_TOKEN` starts no run.
- The comment id of the question is in the name of the decider's run. So a
  later run can see on GitHub whether the start went out.
- The first question gives the 30 minutes. The coordinator asks again only
  after an owner removed `factory:needs-owner`.
- An answer from before the newest question counts.
- The 30 minutes stay a constant.
- The pause stops the question.

**The forged question.** It does not hold a job for more than 30 minutes, and
it does not end a wait for the owner: tests show both. One part stays open:
an account with write access can delete the first question and post a new
one. A test shows it, and SF-COORDINATOR-IDENTITY-1 closes it.

**Tests.** New: `DeciderAsk.Tests.ps1` (the rules and the two calls). In
`Coordinator.Tests.ps1`: a stop before each write on the GitHub Actions host
and with the comment lock, a lost answer, a refusal, failed reads, the pause
and the forged question. In `StepTable.Tests.ps1`: the step. Two tests of
SF-DECIDER-1 in `Coordinator.Tests.ps1` changed on purpose: the first run
that waits now writes the status once, and a question for another item is
followed by the coordinator's own. The code was written before the tests. The
new tests were then run against the old code, and they failed there for the
missing rules.

**Mutation checks.** 58 applied, 58 caught. Four survived at first: the label
that stops the reads, the wait that the status shows, a late event list, and
the words of the run line. Each got a test, and was then caught.

**Found on the way.** A test found a defect in the new code before the first
commit: a `return` inside `@( )` lost its answer, so an issue event with no
time gave no result.

**Not measured.** The GitHub facts of the decider's run (its name, how fast
GitHub lists it, HTTP 404 for a missing file) and the start of the
coordinator by the App's comment. They are in SF-DECIDER-WORKFLOW-1.

**With the comment lock,** a run that stops after its question leaves a claim
for 30 minutes, so that job goes to the owner. The first run uses the GitHub
Actions host, which has no comment lock.

**New item:** SF-DECIDER-NO-ANSWER-RUN-1 (on the GitHub Actions host, no run
sees that the decider did not answer). SF-TEST-RECORD-RUN-LIST-1 now names
the list of the decider's runs too.
