# SF-ARCHITECTURE-DRIFT-1: the architecture document and its pictures stay true when the code changes

**OPEN.** Filed 2026-11-29 by SF-ARCHITECTURE-DOC-1. Kind: tools and documents.

> **Open board** | Open work | 98 | **SF-ARCHITECTURE-DRIFT-1** | **The architecture document is written by hand, and nothing fails when a part it describes changes** |

## What it is

`docs/architecture.md` (SF-ARCHITECTURE-DOC-1) says what is built on `main`
on 2026-11-29. A person wrote each fact from the code:

- the test counts of each part (the `It` blocks of each test file);
- the 9 exported cmdlets, the folders of the module and the boundary files;
- the schema versions;
- which moves of a job are built, and which items are open.

ReadmeQuickStart checks its links, its commands, its design anchors and its
pictures. It does not check these facts. So a merge that adds a cmdlet, bumps
a schema, closes an item the document names as open, or builds the
coordinator's merge call leaves a false sentence in the document.

The two pictures (`docs/images/architecture/`) were written by a script that
the builder kept outside the repository. Nobody can make them again from the
repository today.

## What it must prove

- A test fails when the document names a cmdlet, a folder or a schema
  version that the code does not have, or leaves out an exported cmdlet.
- A test fails when the document lists as not built an item whose file is
  DONE.
- The test counts come from the test files, or the document does not state
  them.
- A tool in `tools/` (`tools/<Verb>-Sf<Noun>.ps1`, with tests) makes both
  pictures, light and dark, from one source, and a test fails when the
  committed pictures differ from what the tool makes.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 12 (should fix): the documents are too large and behind `main`. The design has 81,806 words; `docs/architecture.md:136` says 10 cmdlets (18 are exported); lines 341-344 say schema versions 4, 2 and 4 (9, 3 and 5 are true); line 459 says `actions: read` (it is write); `README.md:314` and `docs/agent-guide.md:204` say settings version 4 (9 is true); design section 11 says the owner approves in the app (lines 5068-5070), and the app only pauses; the pictures date from 2026-11-29. Agents filed 155 items after 2026-12-02 and closed 37.

## Note from SF-README-STATE-1 (2026-12-24)

The first three points are built, in `tests/unit/DocumentState.Tests.ps1`:

- The document names each exported cmdlet and each schema, and no other.
- It states no schema version and no test count.
- Its three lists of open work link no closed item.
- Its permissions of the coordinator workflow are those of the template.

What stays here:

- A check of the folders of the module in section 3.1.
- The tool that makes both pictures.
- One read of the whole document against the code. SF-README-STATE-1 read
  only the facts of finding 12 and the sentences around them. The first line
  of the document still says 2026-12-04.
