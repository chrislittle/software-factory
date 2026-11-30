# SF-README-2: the README says what the factory is and how to use it, in the owner's structure, with pictures

**DONE 2026-11-29.** PR: docs/sf-readme-2. Filed 2026-11-29 at the owner's request. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-README-2** | 2026-11-29. **The README says what the factory is, how a job moves, which tool fills each role, and how to install, update and use it** |

## What it is

The owner reviewed the public README after SF-README-REVIEW-1 and found it
very poor. The findings, all accepted:

1. It describes sandbox details, which mean nothing to a public reader.
2. The diagrams are poor.
3. It uses wrong terms, such as "three kinds of team": not ASD-STE100, and
   "team" is the wrong noun.
4. "Copilot" alone is wrong and unclear. Say GitHub Copilot, and its parts
   by their full names: GitHub Copilot cloud agent, GitHub Copilot code
   review, GitHub Copilot CLI. "Claude" alone the same: say Claude Code.
5. It is full of constraints, measurements and item names. A README says
   what the product is and how to use it. Where a part is not finished, a
   short "Coming" line is better than a status dump.
6. It has no table of contents, and it does not follow the owner's model.
7. It is not written for a novice, and it has no "how to update".
8. It has no real picture of what is built. An architecture document comes
   later as its own item (SF-ARCHITECTURE-DOC-1).

The model is the README of the owner's other public repository, for its
structure and look only: a banner, a one-line statement, a "how it works"
picture, a support summary picture, Where to go, Scope, Install (What you
need; What it creates, and what it costs; The commands; Then), the manual,
a documentation map, Working on the product, Version and Licence. No word,
name or subject of that project is copied.

Linked: SF-README-REVIEW-1 (the review before this one), SF-USER-GUIDE-1
and SF-APP-DEMO-1 (named as "Coming"), SF-DESIGN-PICTURES-1 (the pictures
in the design), SF-SHARING-FILES-1 (the licence, SECURITY.md and
CONTRIBUTING.md, named as "Coming").

## What it must prove

- `tests/unit/ReadmeQuickStart.Tests.ps1` passes: every command in README.md
  has the real parameters, and the commands section has at most 12 lines.
- The gates ProductNames, FactoryWords, NoLiveIdentifiers, SourceHygiene and
  Ledger pass.
- Each picture renders in the light and the dark theme, and its alt text
  says everything the picture says.
