# SF-README-STATE-1: a test fails when README.md calls an item open after it closed

**DONE 2026-12-24.** PR: fix/sf-readme-state-1-a-coming-link-to-a-done-item-fails. Filed 2026-11-29 by SF-README-REVIEW-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-README-STATE-1** | 2026-12-24. **A test fails when a document calls a closed item not finished, and its message says what to change** |

## What is wrong

README.md says many things are "not measured", "not proven" or "not built
yet", each with an item ID. When that item closes, the sentence becomes
wrong, and nothing fails. The README review of 2026-11-29 found such
sentences: the cloud scheduled task coordinator was "built, and not proven"
after SF-COORDINATOR-1 closed with live runs, and the repository was called
private after it went public.

`tests/unit/ReadmeQuickStart.Tests.ps1` already does this for one item: it
fails when README.md says the module is not on the PowerShell Gallery after
SF-GALLERY-PUBLISH-1 closed. The same rule can cover every item ID in a
sentence that says "not", "yet" or "to prove".

**Changed by SF-README-2 (2026-11-29).** README.md names no item ID in its
text any more. Each part that is not finished has a line that starts with
the link `[Coming](docs/backlog/<item file>)`. So the rule now reads those
links: a "Coming" link to a DONE item file is the stale sentence.
`tests/unit/ReadmeQuickStart.Tests.ps1` fails on a link to a file that does
not exist. It does not read the state of the item.

## What it must prove

- A Pester test reads each `[Coming](...)` link in README.md, finds its item
  file, and fails when that item is DONE.
- A planted README text with a "Coming" link to a DONE item fails the test,
  and a planted link to an OPEN item passes.
- A mutation check on the rule.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 12 (should fix): the documents are too large and behind `main`. The design has 81,806 words; `docs/architecture.md:136` says 10 cmdlets (18 are exported); lines 341-344 say schema versions 4, 2 and 4 (9, 3 and 5 are true); line 459 says `actions: read` (it is write); `README.md:314` and `docs/agent-guide.md:204` say settings version 4 (9 is true); design section 11 says the owner approves in the app (lines 5068-5070), and the app only pauses; the pictures date from 2026-11-29. Agents filed 155 items after 2026-12-02 and closed 37.

## Done (2026-12-24)

**The rule.** `tests/unit/DocumentState.Tests.ps1` reads the state of each
linked item with the factory's own reader, `ConvertFrom-SfItemFileHead`.

- It reads every item link of `README.md`, `docs/user-guide.md` and
  `docs/agent-guide.md`, not only a link with the text "Coming". Those three
  documents link an item only to say that work is not finished. "Partly
  built", "Built, not proven yet" and the list under "Coming" are the same
  kind of sentence.
- `docs/architecture.md` also links closed items as the source of a fact. So
  only its three lists of open work are read: what blocks each move, what is
  not in place, and what is not built.
- A DONE or DECIDED item fails. A PARKED item passes only on a line that says
  "parked". A missing item file, or one with no state, fails as Not known.
- The message names the document, the line, the item, and what to do.
  `docs/backlog/README.md` has the same step under Closing an item.

**The stale sentences that it found, checked in the code.**

- `README.md`: the code of the two test runs is built
  (SF-TEST-RECORD-WRITER-1). The workflow and its GitHub App are not. The
  sentence says that now, and links the two open items. The text of the
  picture of the whole factory said "no part runs the two test runs". It says
  "no workflow" now, in both files, in `README.md` and in the design.
- `README.md`, the gaming check: the link names the open sandbox item.
- `docs/architecture.md`, in three places: no part starts a worker on the PC.
  `Invoke-SfPcWorkerRun` does (SF-WORKER-START-PC-1).
- The user guide and the agent guide had no stale link.

**Finding 12 of SF-ARCH-REVIEW-1, each fact against the code.**

- 10 cmdlets, 18 exported: still false. The document names all 18, and a test
  holds the list to the module manifest.
- The schema versions: still false, and two schemas were not in the table.
  The document states no version now. A test holds the table to `schemas/`.
- `actions: read`: still false. A test holds the sentence to
  `factory-coordinator.yml`.
- Settings version 4 in `README.md` and the agent guide: still false. Both say
  "the newest version".
- Approval in the app, design section 11: still false. The section says that
  the app writes the pause only (SF-APP-ACTIONS-1), and that the Claude
  artifact, not the app, needs Claude.
- The test counts of the architecture document also went stale by themselves.
  They are removed, and a test refuses a new one.
- In the same document, the module folders, the boundary files, the settings
  versions that the reader reads and the `mergeCall` value `merge-workflow`
  were not complete. They are corrected.

**Tests.** 41 in the new file, with planted documents for each rule.

**Mutation checks: 38 applied, 38 caught.** 16 on the link rules (T01 to T16),
7 on links in the real documents (T17, D01 to D06), 9 on the facts (A01 to
A09) and 6 on the patterns of a stale number. One mutation did not apply at
first (its text was there two times). It was aimed again, and caught.

**Closed with this item:** SF-ARCH-SCHEMA-TABLE-1. It came to `main` while this
branch was built, and it names the same table.

**Left, each in its item.**

- The size of the design: SF-DESIGN-SPLIT-1.
- The pictures: SF-ARCH-PICTURE-CLOUD-WORKER-1 (a note is added),
  SF-DESIGN-PICTURES-1 and SF-ARCHITECTURE-DRIFT-1.
- One read of the whole architecture document: SF-ARCHITECTURE-DRIFT-1 (a note
  is added).
- The app shows no notification, and no item held that: SF-APP-NOTIFY-1, new.
