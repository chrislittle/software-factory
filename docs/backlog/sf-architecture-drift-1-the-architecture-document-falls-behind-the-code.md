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
