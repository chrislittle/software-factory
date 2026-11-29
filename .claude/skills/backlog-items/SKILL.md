---
name: backlog-items
description: How to write, file, update and close a work item file in docs/backlog/ - the file name, the first lines, the Open board line and its sections, the What it must prove section, the Done section, and a new item for every gap left unfixed. Use when you create, file, update or close a work item file or its Open board line, or review one.
---

# Backlog items

`docs/backlog/README.md` is the reference; `tests/unit/Ledger.Tests.ps1`
holds the rules below.

## The rules

- **One file per work item,** named `docs/backlog/<id-lowercase>-<slug>.md`.
- **Every gap you leave unfixed is its own new item file** in the same branch,
  with its own Open board line. A "Left" note in a Done section alone is not
  tracked.
- **File it the same day.** Never hold pending work in a scratch file, a memory
  note or any folder outside the repository.
- **The board is SHOWN, not stored:** `./tools/Update-SfBoard.ps1` builds it
  from the board lines and fails on a section it does not know. Never commit a
  board.
- The first line is `# ITEM-ID: <one plain sentence>`. The ID is upper case
  letters, digits and dashes, and ends in a number (`SF-GUARD-1`).
- The file says its state in bold, one of: `**OPEN.**`, `**DONE <date>.**`,
  `**PARKED.**` or `**DECIDED.**`.
- Every OPEN or PARKED item has a board line in an open section, and a DONE
  item has none there. No two board lines share a label, and the label is the
  item's own ID.
- Every OPEN item has a `## What it must prove` section: the test, probe or
  sandbox run that shows it works (design rule 7).
- A board line inside a fenced code block is not read: that is how an example
  shows the form.
- A pull request's title, and each commit's subject, start with the item ID.

## The first lines

```markdown
# SF-GUARD-1: the guard refuses any job move without its proof

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.
```

## The Open board line

One line anywhere in the item's file:

```
> **Open board** | Stage 1: pieces | 10 | **SF-GUARD-1** | **The guard refuses a merge without proof for the exact commit** |
```

The fields are the section, the order within it (a whole number), the label
(the item ID in bold), and the text of the row. The sections the board knows,
in this order: `Waiting on the owner`, `Stage 1: pieces`, `Stage 2: flows`,
`Open work`, `Assessed and recorded, not wanted yet`, `Closed since this list
was last checked`. The list lives in `tools/Update-SfBoard.ps1`.

## Closing an item

In the same pull request that does the work:

- Change the status line to `**DONE <date>.** PR: <branch>.`
- Move the board line to the closed section, with order 1, the date and one
  bold sentence of what changed:
  `> **Open board** | Closed since this list was last checked | 1 | **ID** | <date>. **One sentence.** |`
- Append a section whose heading is exactly `## Done (<date>)`: what was
  built, the tests, the mutation checks ("N applied, N caught", each named),
  what was found on the way, and each new item filed for what was left out.
