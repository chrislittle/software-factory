# SF-CI-AFTER-REVIEW-1: the CI of the target runs again in each fix round, also when the review sends the code back

**OPEN.** Filed 2026-12-30 by SF-FIRST-RUN-SANDBOX-1. Kind: design and code.

> **Open board** | Open work | 20 | **SF-CI-AFTER-REVIEW-1** | **On a target with a long CI, each fix round runs the full CI on code that the review then sends back** |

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
A failed CI after the review costs one more round. A target whose CI also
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
