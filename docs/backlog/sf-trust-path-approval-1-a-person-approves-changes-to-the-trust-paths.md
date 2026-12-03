# SF-TRUST-PATH-APPROVAL-1: a change to the factory's guard, merge or GitHub-write code merges with no approval from a person

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-05, the human approval). Kind: owner decision and owner action.

> **Open board** | Waiting on the owner | 16 | **SF-TRUST-PATH-APPROVAL-1** | **The factory's own ruleset asks for no approval, so an AI session can merge a change to the guard by itself** |

## What it is

The factory's `main` is merged by an AI session on the owner's standing
approval (AGENTS.md section 3). The ruleset "protect main" asks for a pull
request and a passed `CI result`, with no approval (`docs/owner-actions.md`,
Done). Every target's coordinator runs factory code with the owner's GitHub
identity (SF-FACTORY-PIN-1). So a change to the code that carries the trust
reaches every target with no person who reads code in the path.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-05) asks for: the factory's ruleset asks for one approval by a person
who reads code, for a change to the trust paths:

- `src/SoftwareFactory/Private/guard/`
- `src/SoftwareFactory/Private/mergeproof/`
- `src/SoftwareFactory/Private/mergecommand/` (the review's list names
  the merge command elsewhere; it carries the merge call)
- `src/SoftwareFactory/Private/external/`
- `src/SoftwareFactory/Private/app/`
- `src/SoftwareFactory/Templates/`
- `src/routines/`
- `.github/`

The owner is not a programmer (AGENTS.md section 7). So the decision is
who that person is, and what happens to a pull request while nobody can
approve it.

## What it must prove

- The owner's decision, written in `docs/design.md` section 12 or 14.
- The GitHub documentation page for a ruleset or code owners rule that asks
  for approval on paths, read with the date.
- A sandbox measurement: a pull request that changes a trust path waits for
  the approval, and one that changes only `docs/` does not.

## Added 2026-12-03 (SF-LOOPS-DESIGN-1)

The owner decided on 2026-12-03 that no person reads code at the seam of a
target's jobs (design sections 3b and 12). This item is about the factory's
own repository, and it still waits for the owner: design section 3b does
not close it.
