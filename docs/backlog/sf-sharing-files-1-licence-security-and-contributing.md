# SF-SHARING-FILES-1: the factory has a licence, a SECURITY.md and a CONTRIBUTING.md

**DONE 2026-12-24.** PR: docs/sf-sharing-files-1-licence-security-contributing. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: documents. The owner decided the licence on 2026-12-10 (SF-OWNER-DECISIONS-1): MIT.

> **Open board** | Closed since this list was last checked | 1 | **SF-SHARING-FILES-1** | 2026-12-24. **The factory has the MIT licence, a security policy and a guide for contributors** |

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

## Done (2026-12-24)

**What changed.**

- `LICENSE`: the standard MIT text, from `_licenses/mit.txt` of
  `github/choosealicense.com` (read 2026-12-24). The copyright line is
  "Copyright (c) 2026 the Software Factory contributors".
- `SECURITY.md`: GitHub's private report form, what to do when the form is
  not there, and that nobody puts a secret in an issue. It holds no contact
  address.
- `CONTRIBUTING.md`: a short page that points to `AGENTS.md`, `CLAUDE.md`,
  `SECURITY.md` and `LICENSE`.
- The places that said there is no licence: `README.md` (Working on the
  product, Licence), `docs/architecture.md` and `docs/owner-actions.md`
  (action 6 is under Done). The review reports and the closed items keep
  their old text, because they are records of their dates.
- `SoftwareFactory.psd1`: `LicenseUri` is the page of the MIT licence on
  choosealicense.com. The address of the `LICENSE` file names a real account
  (CLAUDE.md hard rule 11). `Copyright` says the same as the `LICENSE` file.
- `docs/design.md` has no change: its decision table already says MIT, and
  no part of the factory changed.

**Tests.** New: `tests/unit/SharingFiles.Tests.ps1` (14). Changed on purpose:
the licence test in `tests/unit/ModulePackage.Tests.ps1` said that the
manifest names no licence. Now it holds the manifest to the MIT licence and to
the copyright line of the `LICENSE` file. Before the change, 13 of the 14 new
tests and the changed test failed. The one that passed checks the matchers on
planted text.

**Mutation checks.** 20 applied, 20 caught: four edits of `LICENSE` (the
name, the year, the title, one word), three README links, three edits of
`SECURITY.md` (an address, the secret rule, the route while the form is off),
five links of `CONTRIBUTING.md`, `LicenseUri`, `Copyright`, and each of the
three rules of the licence check.

**Found on the way.**

- Private vulnerability reporting was off on 2026-12-24 (GitHub's REST
  interface answered `"enabled": false`). The owner switches it on:
  owner action 18, SF-PRIVATE-REPORTING-1 (new item).
- A module package built from `src/SoftwareFactory` alone does not hold
  `LICENSE`. SF-MODULE-PACKAGE-1 now names it.

**Sources.** The network of the build session refused `docs.github.com`, so
no live page was opened. The build read the pages in GitHub's documentation
source, `github/docs`, at a commit of 2026-12-23, and the independent review
read the draft advisory page there too. The addresses in the files come from
the paths there. Not verified: that each live page has the same text.

**Not verified yet.** GitHub shows the licence on the repository page only
after the merge. The coordinating session reads it then with
`gh repo view --json licenseInfo`.

**The independent review (2026-12-24): FIX FIRST, each finding fixed.**

- Must fix: owner action 18 and SF-PRIVATE-REPORTING-1 said that the owner
  has no private place for the details while the setting is off. That was
  false. The owner can open a draft security advisory and add the reporter
  (the sources are cited there). Now both say that a
  reporter cannot start a private report, and give the owner's route.
- Note 1: a text on line 2 of `LICENSE` passed. Now the first three lines are
  compared exactly, and the hash holds all the others.
- Note 2: the contact address check now also finds a telephone number and a
  web address outside `docs.github.com`. Its help says exactly what it finds.
- Note 3: `SECURITY.md` tells the reporter to wait for the private place.
- Note 4: owner action 18 names SF-PRIVATE-REPORTING-1.
- The review-traps skill has two new kinds: an absolute negative concluded
  from one setting, and a file held by a hash of only part of it.

`tests/unit/SharingFiles.Tests.ps1` now has 16 tests. Three of them failed
before the fixes. The licence check now has two rules, not three.
Mutation checks of this round: 12 applied, 12 caught: two texts planted in
`LICENSE`, the wait for a private place, a telephone number and a contact
address on the web in `SECURITY.md`, and seven breaks of the licence check
and the contact check.
