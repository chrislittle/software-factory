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

## Done (2026-11-29)

**README.md, rewritten in the owner's structure.** A centred banner, a
statement of what the factory does, "How a job moves" (a picture),
"Supported tools (summary)" (a picture), Where to go, Scope, Install (What
you need; What it creates, and what it costs; The commands; Then), Update
the factory, Use the factory (the stand-in for the user guide),
Documentation map, Working on the product, Version and Licence.

- Every sandbox detail and measurement is out of the README. They are in
  `docs/progress.md` and the items already, so nothing was copied.
- No item ID is in the README text. Each part that is not finished is one
  line that starts with the link `[Coming](docs/backlog/<item file>)`.
- "Team" is gone: the README says "an owner with Claude Code" and "an owner
  with GitHub Copilot". Each product has its full name: Claude Code, GitHub
  Copilot, GitHub Copilot CLI, GitHub Copilot cloud agent, GitHub Copilot
  code review. The old names stay once, in brackets, as ProductNames needs.
- "Update the factory" is from the code on `main`: update the clone; the
  Claude Code cloud scheduled task reads the factory at each run; the
  bootstrap updates an unchanged older module copy in a pull request
  (design section 14.5); a merged `factory/bootstrap` branch stops a second
  run until the owner deletes it (SF-BOOTSTRAP-BRANCH-REUSE-1); the
  coordinator workflow file is not updated (SF-ACTIONS-WORKFLOW-UPDATE-1,
  linked as "Coming").
- The roles picture uses the proof values of the work-type catalogue:
  proven, built and not proven yet (to prove), and not built or none. The
  decider is "not built yet": no code on `main` runs it.

**The pictures,** in `docs/images/readme/`: `banner`, `job-flow` and
`tools`, each a `-light.svg` and a `-dark.svg`, shown with `<picture>` and
`prefers-color-scheme`. Plain shapes, plain text, no external font. Each
alt text says everything its picture says. Each was rendered with Microsoft
Edge in headless mode, in both variants, and looked at.

**Tests.**

- `tests/unit/ReadmeQuickStart.Tests.ps1`, changed on purpose: the owner's
  structure has no "## Quick start". The length check now reads "### The
  commands" under "## Install" (at most 12 lines), with planted texts for
  each heading kind and for a section outside Install. Every command check
  stays as it was. New: every relative link and picture of the README names
  a file that exists, with four planted broken links and three planted good
  ones. The new test failed on the old README for the right reason (no
  "### The commands" under "## Install").
- `tests/unit/SourceHygiene.Tests.ps1` reads `.svg` files. The first
  mutation run showed that a control character in a picture passed.
- Gates on the branch: ReadmeQuickStart 22, ProductNames 35, FactoryWords
  19, NoLiveIdentifiers 21, SourceHygiene 3, Ledger 20.

**Mutation checks: 19 applied, 19 caught (one survivor in the first run, fixed with a test, then caught).**

Each mutation was applied to one file, its test file was run, and the file
was restored in a `finally`. `git status` was clean after each run.

- ReadmeQuickStart: the heading "### The commands" renamed; the section
  made 17 lines; the reader stops only at "## "; the reader ignores the
  "## Install" anchor; the link reader skips `srcset`; the link reader keeps
  the `#anchor`; a "Coming" link to a missing item file; a wrong dark
  picture path; the install command shows `-Tool`; the PowerShell Gallery
  sentence removed. Each caught.
- ProductNames: "(formerly routine)" removed; "routine" in prose. Each
  caught.
- FactoryWords: a target's product word in prose. Caught.
- Ledger: the board line of SF-INTAKE-1 broken; the "What it must prove"
  section of SF-ARCHITECTURE-DOC-1 removed; the Done heading of this item
  removed. Each caught, against a clean baseline run (0 failed).
- SourceHygiene: a control character in `job-flow-dark.svg` SURVIVED the
  first run: the gate did not read `.svg` files. Fixed (the gate reads
  them now); then caught. `svg` taken out of the list again: caught.

**Found on the way, filed:**

- SF-ARCHITECTURE-DOC-1: an architecture document shows each part and how
  the parts connect (the owner's finding 8).
- SF-INTAKE-1: no code makes a job ticket from an item file; the owner
  opens each issue by hand.
- SF-README-STATE-1 changed: README.md names no item ID now, so the rule
  reads the "Coming" links.