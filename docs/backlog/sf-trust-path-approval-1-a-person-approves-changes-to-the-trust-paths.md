# SF-TRUST-PATH-APPROVAL-1: a change to the factory's guard, merge or GitHub-write code merges with no approval from a person

**DECIDED.** Decided 2026-12-10 by the owner (SF-OWNER-DECISIONS-1): no person approves; four checks with no person take the place of the approval. Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-05, the human approval). Kind: owner decision.

> **Open board** | Closed since this list was last checked | 1 | **SF-TRUST-PATH-APPROVAL-1** | 2026-12-10. **Decided by the owner: no person approves a change to the trust paths; attack tests, locked tests, releases only and a second model family take its place** |

## The owner's decision (2026-12-10, SF-OWNER-DECISIONS-1)

No person approves a change to the trust paths. The owner cannot read code,
and the factory has no money to pay a person who reads code. The owner's
words: "I can't read code so how would I approve something I cannot
understand?" and "I have no funding to pay anyone".

Four checks with no person take the place of the approval (design section
12). Each is its own item:

1. **Attack tests** (SF-GUARD-ATTACK-TESTS-1). A fixed list of bad merges
   runs against the guard on every pull request. The guard must refuse
   each one.
2. **Locked tests** (SF-GUARD-ATTACK-TESTS-LOCK-1). A pull request that
   removes or weakens an attack test waits until check 4 passes.
3. **Releases only** (SF-FACTORY-PIN-1). A target runs a factory release,
   never the newest commit of `main`.
4. **A second model family** (SF-TRUST-CROSS-FAMILY-REVIEW-1). A change to a
   trust path merges only after a Claude reviewer and a GitHub Copilot
   reviewer with a model of another family both say SHIP.

These checks are weaker than a person who reads code. Design section 12
says this. The owner answered "yes this is good" to the four checks.

A target's owner with Claude only is not affected by check 4. Only the
factory's own repository changes the trust paths, and it has both tools. A
target runs a release that passed all four checks.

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
