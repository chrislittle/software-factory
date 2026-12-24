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
  only its lists of open work are read: what blocks each move, what is not in
  place, and what is not built. The one row of Public/ is read too, because it
  says what no workflow runs yet. The other rows of that table are not read.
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

**Tests.** 59 in the new file, with planted documents for each rule.

**Mutation checks: 55 applied, 55 caught.** All 55 ran on the code after the
second review round. In the first round, one mutation (A01) did not apply, because its
text was there two times. It was aimed again, and caught.

The rule on links (the test code changed):

- T01: a missing item file passes.
- T02: an item with no readable state passes.
- T03: each closed item passes.
- T04: an open item fails.
- T05: a PARKED item always passes.
- T06: a PARKED item never passes.
- T07: "parked" in the address of the link counts as the words of the line.
- T08: a DECIDED item passes.
- T09: only a link with the text "Coming" is read.
- T10: the heading part of an address is kept.
- T11: the text after a marker never ends.
- T12: a marker that is missing or there two times passes.
- T13: the folder of the document is ignored.
- T14: the backlog README is read as an item.
- T15: the line in the message is wrong.
- T16: a link with a title is not read.

A stale or unread link in a real document (the document changed):

- T17: a README link as HTML.
- D01: a README link to a DONE item.
- D02: a user guide link to a DONE item.
- D03: an agent guide link to a DONE item.
- D04: the same in architecture section 7.
- D05: the same in the list of what is not in place.
- D06: the same in the table of what blocks each move.

The facts of the documents:

- A01: an exported cmdlet left out of the row.
- A02: a cmdlet in the row that does not exist.
- A03: a schema left out of the table.
- A04: another permission in the coordinator workflow.
- A05: a permission left out of the sentence.
- A06: a schema version written again.
- A07: a test count written again.
- A08: a settings version written again in `README.md`.
- A09: a settings version written again in the agent guide.

The patterns of a stale number, each one switched off:

- P1: a schema version.
- P2: a test count.
- P3: a count of exported cmdlets.
- P4: a count of catalogue entries.
- P5: a count of node test files.
- P6: the settings version that the install writes.

The review round:

- R01: the row of Public/ links a DONE item.
- R02: a comment in the permissions block is not taken away.
- R03: a blank line ends the permissions block.
- R04: permissions on the same line as the key are read as none.
- R05: a permission line that is not read ends the block.
- R06: no message for a name that the document leaves out.
- R07: no message for a name that the code does not have.
- R08: no message for a name that is there two times.
- R09: one link covers two paths on its line.
- R10: each link on a line covers each path on it.
- R11: unread paths are read outside the markers.
- R12: a path with no link in architecture section 7.
- R13: the link reader reads nothing.
- R14: a comment line and another permission in the coordinator workflow.

The second review round:

- R15: the marker of a table row reads to the next heading.
- R16: the marker of a table row reads nothing.
- R17: the marker of a table row ends the list that it is in.

**The review round (2026-12-24).** The independent review said FIX FIRST: 4 to
fix, and 2 notes. All six are fixed.

- The architecture document said that a workflow runs `Invoke-SfTestRecordRun`
  and `Publish-SfTestRecord`. Nothing runs them. The row says that now, and so
  does the line about the guard's test record check. The row is one of the
  places where a link to a closed item fails (R01).
- The reader of the workflow permissions stopped at a comment or a blank line,
  and compared a part of the list. It reads the whole block now. A form that it
  does not read stops the test as Not known (R02 to R05, R14).
- "Reads every item file" gave only two counts. It names the document, the
  line and the path, and says how to write the link. It reads the lists of the
  architecture document too (R09 to R12, T17).
- The mutations were named only as ranges. They are listed above.
- Note: the check needed more than 5 links, so closed items could fail it one
  day. That limit is removed. The check of unread paths proves that the reader
  works (R13).
- Note: a failed list of cmdlets or schemas showed only its first 10 names. It
  shows only the difference now (R06 to R08).
- The review-traps skill has the new kind: a gate that compares a partial list
  as the whole.

**The second review round (2026-12-24).** The six fixes are confirmed. There
was one new finding, and it is fixed.

- The marker of the row of Public/ read on to the next heading. So a link to a
  closed item in the row of another folder, as the source of a fact, failed for
  a false reason. A marker that is a table row now reads that one line only. A
  planted table has a closed link in the row, which fails, and closed links in
  the rows and the text beside it, which pass (R15 to R17). A link to
  SF-INTAKE-1 in the real row of `Private/intake/` passes.
- The other three markers were checked. Each reads its list, and then only the
  blank line before the next heading. Section 7 also has its last sentence,
  about the board, with no link.

**Closed with this item:** SF-ARCH-SCHEMA-TABLE-1. It came to `main` while this
branch was built, and it names the same table.

**Left, each in its item.**

- The size of the design: SF-DESIGN-SPLIT-1.
- The pictures: SF-ARCH-PICTURE-CLOUD-WORKER-1 (a note is added),
  SF-DESIGN-PICTURES-1 and SF-ARCHITECTURE-DRIFT-1.
- One read of the whole architecture document: SF-ARCHITECTURE-DRIFT-1 (a note
  is added).
- The app shows no notification, and no item held that: SF-APP-NOTIFY-1, new.
