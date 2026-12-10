# SF-HUMAN-SECURITY-READ-1: no person who reads code has read the code that carries the factory's trust

**DECIDED.** Decided 2026-12-10 by the owner (SF-OWNER-DECISIONS-1): no paid read by a person; one full read by a model of another family takes its place. Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-08, the human read). Kind: owner decision and spend.

> **Open board** | Closed since this list was last checked | 1 | **SF-HUMAN-SECURITY-READ-1** | 2026-12-10. **Decided by the owner: no paid read by a person; a GitHub Copilot model of another family reads all the trust code once** |

## The owner's decision (2026-12-10, SF-OWNER-DECISIONS-1)

The answer is no: the factory pays no person to read the trust code. The
owner's words: "again I have no funding to pay anyone. we have GHCP models
& Claude models in bulk we cannot build confidence?"

In place of the paid read, a GitHub Copilot model of another family than
the factory's builder reads every trust file listed below once, from start
to end (SF-TRUST-CROSS-FAMILY-READ-1). Its report goes in `docs/reviews/`,
and each finding is fixed with a test or filed as its own item. The other
three checks of SF-TRUST-PATH-APPROVAL-1 also cover this item's blind spot.
The owner answered "yes this is good" to this plan.

## What it is

The builder, the reviewer and the security reviewer of the factory are AI
agents (AGENTS.md section 5). They are models of one family, so they can
share a blind spot. The review measured 413 commits in two days and about
3000 lines that carry the trust. No person who reads code has read them.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-08) asks the owner to pay once for a human security read of the trust
files:

- the guard (`src/SoftwareFactory/Private/guard/`);
- the merge proof (`src/SoftwareFactory/Private/mergeproof/`);
- the merge command (`src/SoftwareFactory/Private/mergecommand/`);
- the REST boundary (`src/SoftwareFactory/Private/external/GitHubRest.ps1`);
- the app server (`src/SoftwareFactory/Private/app/`,
  `src/SoftwareFactory/Private/external/AppServerListener.ps1`);
- the coordinator workflow template;
- the cloud scheduled task prompt (`src/routines/coordinator.prompt.md`).

This is a spend and a choice of person, so it is the owner's decision
(design section 12).

## What it must prove

- The owner's decision: yes or no, when, and the spend limit.
- If yes: the reader's report saved in `docs/reviews/`, and each finding
  fixed with a test or filed as its own item.

## Added 2026-12-03 (SF-LOOPS-DESIGN-1)

The owner decided on 2026-12-03 that no person reads code at the seam of a
target's jobs (design sections 3b and 12). That decision is about the jobs
of a target. It does not answer this item, which is one read of the
factory's own trust code, and this item still waits for the owner.
SF-GAMING-REVIEW-1 takes the blind spot of one model family for each job:
where the registry has a choice, a reviewer of another model family checks
the fix.
