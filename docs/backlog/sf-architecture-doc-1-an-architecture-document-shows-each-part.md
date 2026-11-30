# SF-ARCHITECTURE-DOC-1: an architecture document shows each part of the factory and how the parts connect

**OPEN.** Filed 2026-11-29 by SF-README-2 at the owner's request. Kind: documents.

> **Open board** | Open work | 97 | **SF-ARCHITECTURE-DOC-1** | **A newcomer has no picture of what is built and how the parts connect** |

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
