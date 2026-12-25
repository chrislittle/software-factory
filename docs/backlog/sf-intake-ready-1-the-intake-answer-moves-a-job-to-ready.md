# SF-INTAKE-READY-1: nothing moves a job from To sort to Ready, so every job stops at To sort

**DONE 2026-12-24.** PR: feat/sf-intake-ready-1-to-sort-to-ready. Filed 2026-12-14 by SF-DECIDER-1. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-INTAKE-READY-1** | 2026-12-24. **When the decider says that the factory can do a job, and each job fact is known, the coordinator moves it to Ready** |

## What is wrong

Design section 4 (The intake step, All facts written): a job with every
job fact waits at To sort for the decider's intake answer, eligible or not
for the factory. Nothing reads that answer, and nothing moves the job to
Ready.

The intake answer is not in any schema: `job-facts-answer` v1 holds the
scope, the complexity and the risk only. SF-DECIDER-1 did not build the
move: a new answer document (or a schema change to `job-facts-answer`), the
step that moves the job, and its kill-resume test do not fit in one
reviewable pull request with the reader.

## What it must prove

- Design sections 4 and 6 first: where the intake answer lives (a new field
  of `job-facts-answer`, with a schema bump, or a new schema), and what "not
  for the factory" does to the job ticket.
- The answer is read by the trusted reader of SF-DECIDER-1 (only a decider
  source of its own; two answers that do not agree are Not known).
- eligible, with every job fact, moves the job from To sort to Ready; not
  for the factory, not sure or no answer makes the job wait for the owner.
- A kill-resume test of the move (hard rule 3).
- A mutation of each rule, caught.

## Done (2026-12-24)

**What changed.** Design sections 4, 5 and 6 first. The document
`job-facts-answer` is version 2: it has the field `intake`, with the answer
eligible, not for the factory or not sure. The decider's prompt asks for it,
`New-SfDeciderAnswerComment` writes it, and `ConvertFrom-SfJobFactsAnswer`
reads it. When the trusted answer says eligible, and every job fact is on the
job ticket or not needed, the step `move-to-ready` moves the job.

No decider workflow runs yet (SF-DECIDER-WORKFLOW-1). So today each job at
To sort waits for the owner, as before. The reason now says what the owner
can do.

**What was decided** (design section 4, The intake answer):

- One document holds the four answers, so one question gives one answer, and
  the trust rules of the reader hold for the intake answer too. A version 1
  answer is refused by its number, and the job waits for the owner.
- The coordinator reads and asks the decider for each job at To sort, also
  when each fact is on a label.
- The facts go on the job ticket first. The next step of the same run reads
  the job fresh and moves it.
- Not for the factory, not sure or no answer: the job waits for the owner.
  To build it, the owner sets the label Ready by hand. To stop it, the owner
  closes the job ticket.
- An owner who removes only `factory:needs-owner` gets the same true reason
  again. While a trusted answer is there, no second decider run starts.
- The answer still counts after a change of the item file. An owner who
  deletes the answer comment and removes the label gets a new answer.
- The decider is not sure of the risk only, and the rules say normal: an
  owner accepts a normal risk by ending the wait that names this doubt, after
  the answer that the job has now came. The end of another wait, or of the
  wait of an older answer, accepts nothing.
- The label repair finishes a move from To sort to Ready that a stop cut in
  two.

**SF-INTAKE-OWNER-REASON-1 is closed by the same rule.** The decider is now
read again after a stop, so the reason still names the risk.

**A defect of the reader, found by a security pass, proved and fixed.** A
question line with a job number too big for a 64-bit integer, in a comment of
any account, made `Get-SfJobFactsAnswer` throw. Each run then failed to read
that job. The numbers are now compared as text.

**Tests.** The tests of the rules, the prompt, the reader and the step were
written first, and they failed for the missing rules. The new tests in
`Coordinator.Tests.ps1` came after the code; the mutation checks prove them.
`Coordinator.Tests.ps1`: the move on both hosts; a stop before each
write of the move, with and without the fact labels, on the GitHub Actions
host and with the comment lock; the answers that move nothing (forged,
edited, two that disagree, for another item or job ticket, a failed read);
the owner's removal; the risk doubt; the label repair. Also
`JobFacts.Tests.ps1`, `DeciderAnswer.Tests.ps1`, `DeciderAsk.Tests.ps1`,
`DeciderPrompt.Tests.ps1` and `StepTable.Tests.ps1`. Tests of the old rule
changed on purpose: a job with an eligible answer now goes on to Building in
the same run, and a job with each fact on a label is now asked.

**Mutation checks.** 48 applied, 48 caught. They cover:

- the answer: version 1 read, the intake answer ignored, not sure or not for
  the factory taken as eligible, a missing answer taken as eligible, the
  intake answer left out of the agreement, the number read as an integer, the
  comment writer and the prompt with no intake answer;
- the move: ready with labels to add, no ready, the step with no added or no
  removed label, the step with another state, and each other key beside
  ready;
- the risk: the doubt dropped, the accepted risk with no owner, after another
  wait or with a cause, each read that is not needed, each failed read, and a
  wait with no readable time;
- the label repair: no move from To sort, the state with no status comment,
  the job at Ready with an old status, and a move to another state.

Eight survived at first. Seven had no test, and each has one now. The
eighth was a condition that could change nothing, and it is removed.

**Independent review.** FIX FIRST on the first commit. The end of an old wait
accepted the same doubt of a new answer, when the run that asked again never
wrote its status. The removal must now come after the answer, with four tests
of the coordinator and the rule tests. The sentences that said that only a job
with a missing job fact waits now say each new job. A failed read makes the
owner accept the risk again: SF-RISK-ACCEPT-FAILED-READ-1. Seven mutations of
this fix, seven caught. Then SHIP.

**Joined with SF-OWNER-LABEL-RULE-1.** Its owner-only rule holds at To sort
too, and it comes before the job facts and the move. So a removal of
`factory:needs-owner` by another account accepts no risk, and the reason says
who must remove it. The risk check now uses the one list of issue events that
the label rules read.

**Not measured.** No model gave an intake answer, and no sandbox run moved a
job. SF-DECIDER-SANDBOX-1 now names both.

**Left out.** The sentences of what "done" means are SF-DONE-MEANS-INTAKE-1:
that step can go between the facts and the move. The label Ready that another
account sets by hand is not checked here.
