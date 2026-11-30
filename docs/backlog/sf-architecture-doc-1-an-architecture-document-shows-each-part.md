# SF-ARCHITECTURE-DOC-1: an architecture document shows each part of the factory and how the parts connect

**DONE 2026-11-29.** PR: docs/sf-architecture-doc-1. Filed 2026-11-29 by SF-README-2 at the owner's request. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-ARCHITECTURE-DOC-1** | 2026-11-29. **An architecture document shows what is built on main, where each part runs and what it reads and writes, with two pictures** |

## What it is

The owner reviewed the public README on 2026-11-29. One finding: the README
gives no real picture of what is built. `docs/design.md` holds every rule,
but it is long, and it mixes what is built with what is decided and not
built.

An architecture document, for example `docs/architecture.md`, shows:

- each part on `main`: the coordinator and its hosts, the guard, the step
  table, the work-type registry, the settings file, the bootstrap, the
  control panel, the merge command;
- what each part reads and writes on GitHub (labels, the status comment,
  the item files, the pull request);
- where each part runs, for an owner with Claude Code and for an owner with
  GitHub Copilot;
- which parts are not built yet, each as a short "Coming" line.

The pictures are SVG files with a light and a dark variant and a full alt
text, as in README.md (`docs/images/readme/`). Every sentence is ASD-STE100
with real terms (CLAUDE.md hard rule 9).

README.md names this document as coming, with a link to this file. Change
that line to a link to the document when this item closes.

## What it must prove

- Each part, line and sentence matches the code on `main`, checked by an
  independent review against the code, with file paths.
- The gates ProductNames, FactoryWords, NoLiveIdentifiers and SourceHygiene
  read the document (ProductNames reads only the files in its list: add it).
- Each picture renders in the light and the dark theme, and its alt text
  says everything the picture says.

## Done (2026-11-29)

**What changed.**

- `docs/architecture.md`: what is built on `main` today, in seven sections
  with contents. The parts at a glance; how a job moves through the code;
  each part (code folder, reads, writes, tests); where state lives and the
  external call boundary; the security model; the technology and its
  trade-offs; what is not built yet, with links to the items.
- Two pictures in `docs/images/architecture/`, each as a light and a dark
  SVG with a full alt text: the system (`system-*.svg`) and the job flow
  (`job-flow-*.svg`). Plain shapes, system fonts, no outside file. Each was
  checked in headless Microsoft Edge in both themes and looked at.
- README.md links the document in "Where to go", in the documentation map,
  and in place of the "Coming" line.

**Found on the way, said in the document.** No factory code starts a
worker: the coordinator's "start" is the start record comment, and the
work-type scripts do not exist (SF-WORKTYPE-SCRIPTS-1). The security reviewer
starts only for a `risk:` label, which nothing writes yet
(SF-ROUTE-RISK-LABEL-1).

**Tests.** `tests/unit/ReadmeQuickStart.Tests.ps1` has a new Describe with
13 test blocks: the README links the document in its text and in the map;
the "Coming" line is gone; each command in a fenced block is real; each link
names a file from the docs folder; each link into `docs/design.md` names a
heading there; each contents link names a heading; no rejected word and no
"team"; each picture is a light and dark pair in `docs/images/architecture`
whose alt text is the desc text of both files and at least 100 characters;
no picture file loads an outside font, image or script. Planted defects
prove each matcher. `tests/unit/ProductNames.Tests.ps1` reads the document
and checks its two "formerly" names. The gates ReadmeQuickStart,
ProductNames, FactoryWords, NoLiveIdentifiers, SourceHygiene and Ledger pass.

**Mutation checks: 14 applied, 14 caught.** Each run failed exactly the test
named: M1 the dark variant of another picture; M2 an alt text that is not
the desc text; M3 a picture file that is not there; M4 a document with no
picture; M5 an alt text that is too short; M6 a contents link to no heading;
M7 "team"; M8 commands read from outside fenced blocks; M9 the README map
row removed; M10 the README "Coming" line put back; M11 a design anchor that
is not a heading; M12 an outside image in a picture file; M13 ProductNames
not reading the document (3 tests failed); M14 one word changed in an alt
text.

**Main moved during the build.** SF-COORDINATOR-GUARD-1 merged before the push. The document was brought up to date: the coordinator now asks the guard with a fresh merge proof and names the merge command on an allow, and it still makes no merge call. Section 7 now names SF-COORDINATOR-MERGE-1 and SF-READY-TO-MERGE-1. The gates table names CoordinatorNoMerge. The test counts of the changed files were counted again.

**Fact-check round 1 (independent check of commit 67ae6c3: FIX FIRST).**

- Reviewers were said to read a start record and write an end record. The
  reviewer agent writes only its `Verdict:` comment; the coordinator reads a
  reviewer as finished from its verdict record on its start commit. Fixed in
  section 1, in system arrow 6 and in the alt text.
- "The same code on both hosts" and "opens the pull request" said nothing
  of the GitHub Actions token, which can only read pull requests. Fixed in
  sections 1, 2, 3.3 and 5, and in system arrow 5 (SF-ACTIONS-HOST-PR-1).
- "A risk label adds the security reviewer" did not say that nothing writes
  one. Fixed in sections 2, 3.5 and 5, and in job-flow move 4
  (SF-ROUTE-RISK-LABEL-1).
- This Done section said the coordinator asks the guard with no merge
  proof, which was out of date after SF-COORDINATOR-GUARD-1 merged. Fixed.
- "One reason for each check" is now "for each check that refuses or is Not
  known".
- Notes, each fixed: the chain from `Resolve-SfCoordinatorGuardStep` to the
  guard; `pwsh` is downloaded only when `command -v pwsh` finds none; the
  merge call depends on `mergeCall` (move 8 and section 2); the GitHub
  Actions workflow has no schedule (arrow 4); both coordinator hosts are
  drawn dashed, as `to-prove`; the alt sentences are shorter.
- The reviewer was shown on the PC and given the Claude GitHub App. The two
  do not fit in the code either, so section 5 says so, and the gap is filed
  as SF-REVIEWER-SOURCE-MATCH-1.
- The trap check: section 2 now has a table of the open items that block
  each move.
- Section 6 says what the independent security and engineering review
  recommends for the delivery choice. The bullet that this branch first
  added to the SF-SECURITY-REVIEW-1 item is taken out again: that item is on
  its own branch.
- Both pictures were made again, checked in headless Microsoft Edge in both
  themes, and looked at. The touched test files and the full suite pass.

**Left, as their own items.** SF-REVIEWER-SOURCE-MATCH-1: a reviewer on the PC posts with no GitHub App, so its verdict does not match its trusted source. SF-ARCHITECTURE-DRIFT-1: the facts of the
document are written by hand and nothing fails when the code changes, and
the pictures have no tool in the repository that makes them again.
