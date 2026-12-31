# SF-REVIEW-AFTER-CI-1: the reviewers start on a pushed head before its CI result exists, also when the builder said a test failed

**DONE 2026-12-31.** PR: feat/sf-ci-after-review-1-the-pull-request-opens-after-the-review. Filed 2026-12-16 by SF-CLOUD-TEST-TOOLS-1. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-REVIEW-AFTER-CI-1** | 2026-12-31. **Decided: the review does not wait for CI, because the pull request opens after the review** |

## What it is

Since SF-CLOUD-TEST-TOOLS-1 (review of round 2, 2026-12-16), a cloud
builder pushes also when a test still fails. Its end record says
`finished`, and its second line says `Tests: failed.`. The builder never
keeps its commits back.

The step table (`Get-SfNextStep`, state Building) starts a builder again
only when it reads a failed `CI result` on the pushed head. When CI has no
result yet, it starts the reviewers (`Get-SfNextStep.ps1`, the Building
branch: `$ciHead.Result -eq 'failed'` is the only CI check before the
reviewers start). The coordinator usually runs on the builder's end record,
before CI ends. So the reviewer, and on a risky path the security reviewer,
read code that the builder already said is red.

No unproven commit can merge: the failed `CI result` sends the job back to
a builder at CI, and a fix verdict does at Review. The cost is a review
(and a security pass) for each red push. `tests/unit/StepTable.Tests.ps1`
("a builder pushes a head whose tests fail") pins today's answer.

The coordinator reads only the first line of an end record
(`ConvertFrom-SfWorkerEndRecord`), so the `Tests: failed.` line cannot
steer the step table today. A fix must not make that line a proof: only
`CI result` is (hard rule 12).

## Options

- At Building, wait for a `CI result` on the pushed head before the
  reviewers start. This costs time on every job, also a green one.
- Wait for the `CI result` only when the builder's end record says
  `Tests: failed.`. This makes the coordinator read the second line, as a
  hint for a wait and never as proof.
- Keep today's answer, and accept the cost of the review.

The choice touches spend (design section 12): the coordinating session
decides it, and says it to the owner.

## What it must prove

- A step table test: at Building, the builder has finished from commit A,
  the head is commit B, and CI on B has no result yet. The step table gives
  the answer of the chosen option, and starts no reviewer when the option
  says to wait.
- A step table test: when CI then fails on B, a builder starts again in
  the same round, with the failing test.
- A mutation check for the new condition.
- `docs/design.md`, section 5 (the step table) and section 7 (The test
  tools of a cloud worker), say the chosen rule.

## Done (2026-12-31)

Decided with SF-CI-AFTER-REVIEW-1 (design section 14.5, The review does not
wait for CI): keep the answer of the step table. In the first round, no CI of a
pull request exists before the review, so a wait could never end. Only a job
with an open pull request, after a red CI, has a review and a CI at the same
time. Its cost is one review at most for a red head. A failed `CI result` that
the coordinator reads at Building still starts the builder again.

- Code: none. The step table gives the decided answer.
- Tests: the two step table tests of "What it must prove" were there. The one
  that named this item as open now names the decided rule.
- Mutation check: a wait for `CI result` before the reviewers start makes the
  test fail (listed in SF-CI-AFTER-REVIEW-1).
- Design sections 5, 7 and 14.5 say the rule.
