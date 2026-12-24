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
- The earliest question or decider run of the job gives the 30 minutes. While
  one of them is on GitHub, the coordinator asks again only after an owner
  removed `factory:needs-owner`.
- An answer from before the newest question counts.
- The 30 minutes stay a constant.
- The pause stops the question.

**The forged question.** It does not hold a job for more than 30 minutes, and
it does not end a wait for the owner: tests show both. An account that
deletes the question and also its workflow run makes the coordinator ask
again. A test shows it, and SF-DECIDER-ASK-RECORD-1 closes it.

**Tests.** New: `DeciderAsk.Tests.ps1` (the rules and the two calls). In
`Coordinator.Tests.ps1`: a stop before each write on the GitHub Actions host
and with the comment lock, a lost answer, a refusal, failed reads, the pause
and the forged question. In `StepTable.Tests.ps1`: the step. Two tests of
SF-DECIDER-1 in `Coordinator.Tests.ps1` changed on purpose: the first run
that waits now writes the status once, and a question for another item with no
decider run is followed by the coordinator's own. In round 0 the code was
written before the tests. The new tests were then run against the old code, and they failed there for the
missing rules.

**Mutation checks** (run again in review round 1). 80 applied, 80 caught.

In the rules, the step and the calls (50; `DeciderAsk.Tests.ps1`,
`StepTable.Tests.ps1`): foreign removal accepted; status wait ignored;
status wait time compare inverted; late removal is an answer; unread events
ok; no owners ok; bad event ok; event order by time only; usable not
checked; role not checked; key not checked; mark not checked; start id not
checked; ask with id ok; branch not checked; pause does not stop the ask;
pause words; ask beside labels or owner; any error is 404; event filter;
branch filter; inputs order swapped; no id accepted; need: complexity word;
need: too big; need: complexity present; earliest record: newest instead;
limit off by one; older question never counts; older question always counts;
older question of a new run lost; own old run lost; owner answer ignored for
questions; owner answer ignored for runs; owner answer second excluded; 404
not a cause; runs do not count as asked; questions do not count as asked;
started run does not stop the start; name not compared; name start open;
name end open; name case; run with no time skipped; run with no name
skipped; cause always no answer; cause always no run; no grace; grace off by
one; too new shares the words of asked.

In the coordinator run (30; `Coordinator.Tests.ps1`): decider off still
asks; needs-owner label still asks; needed not checked; status wait not
read; events failure ignored; runs failure is no workflow; pause not read;
pause failure lost; answer replaced not used; no dispatch; status written
when not confirmed; action words lost; more steps after the ask; failed read
of the ask lost; ask not in the facts; another workflow file name; outcome
words; events not-known ignored; no owner ended it ignored; runs not-known
ignored; series start not given; start sends a new question; refused
dispatch swallowed; lost dispatch answer is a refusal; lost question answer
stops the job; question with no id stops the job; refused question
swallowed; refused question words lost; refused dispatch words lost; posted
question not kept.

Survivors on the way, each closed with a test: the label that stops the
reads, the wait that the status shows, a late event list, the words of the
run line, and the general words of a failed ask. One more survivor was a
line that did nothing, and it is removed. The first count (58) had missed
the kept id of the posted question: the review found it.

**Found on the way.** A test found a defect in the new code before the first
commit: a `return` inside `@( )` lost its answer, so an issue event with no
time gave no result.

**Not measured.** The GitHub facts of the decider's run (its name, how fast
GitHub lists it, HTTP 404 for a missing file) and the start of the
coordinator by the App's comment. They are in SF-DECIDER-WORKFLOW-1.

**With the comment lock,** a run that stops after its question leaves a claim
for 30 minutes, so that job goes to the owner. The first run uses the GitHub
Actions host, which has no comment lock.

**New items:** SF-DECIDER-ASK-RECORD-1 (who deletes the question and its run
starts the decider again) and SF-DECIDER-NO-ANSWER-RUN-1 (on the GitHub
Actions host, no run sees that the decider did not answer). SF-TEST-RECORD-RUN-LIST-1 now names
the list of the decider's runs too.

**Review, round 1** (of cb9b35c; tests first this time):

1. A deleted or edited question made the coordinator ask and pay again, and
   the 30 minutes started again. Fixed: a run of the decider workflow for the
   job counts as asked too, and the 30 minutes go from the earliest record.
   Tests: deleted, edited, and deleted and posted again, four times each.
   What stays open is SF-DECIDER-ASK-RECORD-1.
2. A question less than 2 minutes old with no run on the list wrote the status
   "The coordinator asked the decider". Fixed: the run writes no status, and
   the run line says Not known.
3. No test failed without the kept id of the posted question. Fixed: a test
   with a second round in one run, while GitHub lists the question late.
4. The design said that no answer comes after the job went to the owner.
   Corrected: a late answer changes nothing, because the label stops each
   step. A test shows it.
5. The owner read "did not answer" when no decider run started. Fixed: the
   reason says that GitHub lists no run.
6. A refused question gave no reason from GitHub. Fixed: the reason says that
   GitHub refused the question. Found beside it: a question with no comment id
   in GitHub's answer stopped the job. It is Not known now.
7. Two new trap kinds are in the review-traps skill.

**Review, round 2** (of e586fc8): one finding, from the fix of round 1. The
step for a question less than 2 minutes old used the shared wait of the step
table. That wait writes the count of failed reads as 0. The write gave the
status a new time, so the next run did not accept the owner's answer. Fixed:
the step does not use the shared wait. Two tests, one of the step and one of
the whole sequence, failed before the fix. The new trap kind is in the
review-traps skill.

**Review, round 3** (of cbe6759): one finding, from the fix of round 2. The
step wrote nothing at all, so the count of failed reads stayed at 3 after a
run whose reads all worked. One later failed read then sent the job to the
owner with "in 3 runs in a row". Fixed: with a count above 0 the step writes
the status with the count 0 and with no wait for the owner. Tests: the counts
3, 1 and 0, and the whole sequence with one more failed read. They failed
before the fix. A run whose question or start GitHub did not confirm still
writes no status, so it leaves the count (design section 14.1).
