# SF-MERGE-IDENTITY-BYPASS-1: GitHub lets any worker merge around the guard, because no rule limits who can change main

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-02, part 2). Kind: design, owner action and code.

> **Open board** | Waiting on the owner | 15 | **SF-MERGE-IDENTITY-BYPASS-1** | **Any worker can merge past the guard: the merge GitHub App design and the readiness line are built, and the sandbox probe waits for the owner's App and rulesets** |

## What it is

The guard is the only merge path in the factory's own code. GitHub knows
nothing of the guard. Every worker writes to GitHub with the owner's account,
and that account can merge a pull request. On the factory's own repository
the ruleset asks for a pull request and a passed `CI result`, with no
approval (`docs/owner-actions.md`, Done). So a PC builder that runs
`gh pr merge` on its own pull request merges with no guard and no review.

For a cloud worker, the only measured barrier to a direct merge call is the
cloud scheduled task's auto mode safety check (`docs/design.md` section 5,
the Merge row of the measured table). That check is a model, not a permission. Whether
the Claude cloud proxy passes the call when the check allows it is not
verified.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-02) asks for this target design:

1. The factory's merge identity (a GitHub App) is the one bypass actor of a
   ruleset on `main`. No worker holds that App's token. Then GitHub refuses
   a merge that the guard did not make.
2. Until then, `docs/design.md` and the README say in one plain sentence
   that the guard is a rule of the factory, not a rule of GitHub.

The readiness check that reads the rules themselves is SF-READY-PROOF-1.
The reviewer's own identity is SF-REVIEWER-APP-1. This item is the merge
identity and the ruleset.

## What it must prove

- The design change in `docs/design.md` first: which identity is the one
  bypass actor, who holds its token, and what each worker holds instead.
- A sandbox probe, run by the owner: a worker's token tries
  `PUT pulls/<n>/merge` and a push to `main`, and GitHub refuses both. The
  merge identity's call with the guard's allow merges.
- The GitHub documentation page for ruleset bypass actors, read with the
  date.
- The plain sentence in the README and `docs/design.md` until the ruleset
  is in place.
