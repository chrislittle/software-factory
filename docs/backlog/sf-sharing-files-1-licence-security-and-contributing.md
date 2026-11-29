# SF-SHARING-FILES-1: the factory has a licence, a SECURITY.md and a CONTRIBUTING.md

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: documents. Waits for the owner's decision.

> **Open board** | Waiting on the owner | 11 | **SF-SHARING-FILES-1** | **The factory has no licence, no security policy and no guide for contributors, so nobody else can use it** |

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
