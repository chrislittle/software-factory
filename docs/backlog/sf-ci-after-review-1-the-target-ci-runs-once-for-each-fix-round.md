# SF-CI-AFTER-REVIEW-1: the CI of the target runs again in each fix round, also when the review sends the code back

**DONE 2026-12-31.** PR: feat/sf-ci-after-review-1-the-pull-request-opens-after-the-review. Filed 2026-12-30 by SF-FIRST-RUN-SANDBOX-1. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-AFTER-REVIEW-1** | 2026-12-31. **The pull request of a job opens after the review, so the CI does not run on code that the review sends back** |

## What is wrong

The cloud builder opens the pull request when it ends its round (design section
14.5, Who opens the job's pull request). So the CI runs at once, before the
review. When the review says FIX FIRST, the builder pushes again and the CI runs
again. Reviewers change no code, so they start no CI.

Measured 2026-12-30 in the public sandbox (job ticket 11): CI passed on commit
ac25ccc5, and the review sent that commit back. The CI there takes about one
minute. The owner has projects with a CI of about 20 minutes and asked for
this.

## Decided 2026-12-30 by the owner

The factory uses the order that the owner's other project uses, for every
target. There is no setting for it. The length of the CI is not known at the
install, and it grows.

1. The builder runs the changed tests while it works, and the full suite one
   time at the end of its round. It pushes the branch and opens no pull request.
2. The review reads the branch, and then the security pass on a risky path. A
   finding goes back to the builder on the same branch. No CI runs for it.
3. After SHIP (and PASS), the pull request opens. The CI of the target runs
   then, on the commit that passed.
4. The guard asks for `CI result` on that exact commit, as today (hard rule 12).

What this does not save: the builder still runs the full suite in each round.
A failed CI after the review costs one more builder run and one more review, in
the same round. A target whose CI also
starts on each push of a branch still runs it in each round.

This replaces the choice of 2026-12-28 in design section 14.5 (The pull request
is open before the review). That choice came from one limit: a pull request
that the coordinator opens with `GITHUB_TOKEN` gets CI runs that wait for an
approval.

## Open: who opens the pull request after the review

The coordinator on the GitHub Actions host cannot, because of the limit above.
Read GitHub's pages and measure in the sandbox before the choice. Candidates:

- a short cloud session that runs only `Open-SfJobPullRequest`;
- the last reviewer's session, after its verdict. The reviewer then gets a
  write, so this needs the security pass;
- a GitHub App of the owner. This needs the owner's hands and a branch scan.

Two cases need their own answer:

- A reviewer that reads only a pull request, for example Copilot code review,
  needs a draft pull request first (design section 5, the step table;
  SF-STEP-DRAFT-PR-1).
- The Copilot cloud agent opens its own pull request (design section 7).

Decide SF-REVIEW-AFTER-CI-1 with this item: that item asks if the review waits
for the CI. With this order there is no CI before the review.

## What it must prove

- A job with one fix round starts the CI of its pull request one time, on the
  commit that the review passed.
- A review that says FIX FIRST opens no pull request.
- No merge is possible with no `CI result` on the exact commit, with a mutation
  check.
- A failed CI after the review sends the job back to the builder, and the new
  commit gets a new review.
- A kill-resume test for the step that opens the pull request.
- A sandbox run with one fix round, with the run ids.

## Done (2026-12-31)

What changed (design section 14.5, Who opens the job's pull request):

- A builder opens no pull request. It runs the changed tests while it works and
  all the tests one time at the end of its round.
- Each reviewer runs `Open-SfJobPullRequest` one time after its record. The
  command reads the job fresh and asks the step table. It opens the pull
  request only when the review is complete on the commit of that session. It
  refuses the start record of a builder.
- The command writes one note on the job ticket. The note starts a run of the
  coordinator, because a new pull request starts none.
- On the GitHub Actions host, a job with a complete review and no pull request
  waits 15 minutes, and then for the owner. No session starts for it.
- The control panel says that a job before CI has no pull request yet. Four jobs
  of the demo lost their early pull request.
- The guard did not change.

Decided with it: SF-REVIEW-AFTER-CI-1 (the review does not wait for CI) and
SF-ACTIONS-HOST-PR-BUILDERS-1 (any builder). GitHub Copilot keeps its order: its
cloud agent opens its own pull request, and its code review needs a draft
(SF-STEP-DRAFT-PR-1).

Tests: `JobPullRequest.Tests.ps1` (the command, with a stop before and after
each write, two reviewers that end together, and each refusal),
`StepTable.Tests.ps1` (the wait and its limit), `Coordinator.Tests.ps1` (the wait
inside a run, and the whole life of a job on the GitHub Actions host with the
pull request after the verdict), `CloudWorkerRoutine.Tests.ps1`,
`CloudReviewerRoutine.Tests.ps1`, `RecordWrite.Tests.ps1`,
`WorkerJobText.Tests.ps1` and `app-one-job.test.js`.

Mutation checks: 43 applied, 43 caught (four survived at first, and each got a test). The guard's own tests hold "no merge
with no `CI result` on the exact commit" (`Guard` tests, not changed).

The independent review of commit d57c04ac said FIX FIRST. What was done:

- A `not-opened` note of the first reviewer stopped the wait for the last one,
  and the job went to the owner. Now the note names its worker. Only the note of
  the session with the newest needed verdict counts, and only when it is not
  older than that verdict. Tests run both orders, with a coordinator run between
  the last verdict and the last command.
- A session that stopped between the POST and the note left no note, and a
  second run wrote none. Now a second run writes it.
- Design section 14.5 and both guides give the order of an update: the module
  copy first, then the prompts. `docs/owner-actions.md` has it as action 23.
- "One more round" after a red CI was wrong. The code keeps the round.
- SF-FLOWS-1 still named the builder as the part that opens the pull request.
- The sentence of the job panel is not changed: SF-LATE-WORKER-NO-RUN-1 holds
  it.

Mutation checks of this round: 21 applied, 21 caught.

The full suite then found one call that the no-merge gate does not allow
(`get_Keys` in the read of the notes). The code changed, and the gate did not.

Not done here:

- The sandbox run with one fix round and its run ids. It is now the steps of
  SF-ACTIONS-HOST-PR-SANDBOX-1.
- The owner opens the pull request when no session opened it:
  SF-PR-OPEN-RECOVERY-1.
- SF-LATE-WORKER-NO-RUN-1 now also holds the wait of 15 minutes: with no
  schedule, no run can come after it.
- The pictures of the user guide show the demo of before: SF-GUIDE-IMAGES-1.
