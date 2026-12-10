# SF-SHARING-FILES-1: the factory has a licence, a SECURITY.md and a CONTRIBUTING.md

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: documents. The owner decided the licence on 2026-12-10 (SF-OWNER-DECISIONS-1): MIT.

> **Open board** | Open work | 12 | **SF-SHARING-FILES-1** | **The factory has no licence file, no security policy and no guide for contributors: the owner chose the MIT licence** |

## The owner's decision (2026-12-10, SF-OWNER-DECISIONS-1)

- The licence is MIT. The owner answered "agree" to the MIT recommendation.
- The repository is already public: `gh repo view --json visibility` gave
  `PUBLIC` on 2026-12-10. The text below that says "private" is from
  2026-11-29.
- The `LICENSE` file is the standard MIT text. Its copyright line names no
  person (CLAUDE.md hard rule 11): it says "the Software Factory
  contributors".

## What it is

The factory's repository is private, with no licence, no `SECURITY.md` and
no `CONTRIBUTING.md`. The owner decides the licence, and whether the
repository goes public (docs/owner-actions.md). A public repository also
gets branch protection with no paid plan (SF-ARCH-REVIEW-1, finding Q1.2).

After the decision, this item adds:

- `LICENSE` with the licence the owner chose;
- `SECURITY.md`: how to report a security defect, and that nobody puts a
  secret in an issue;
- `CONTRIBUTING.md`: a short page that points to AGENTS.md and CLAUDE.md.

## What it must prove

- The three files exist, and the NoLiveIdentifiers test passes on them (no
  real name or email: CLAUDE.md hard rule 11).
- GitHub shows the licence on the repository page (read with `gh repo view
  --json licenseInfo`).
