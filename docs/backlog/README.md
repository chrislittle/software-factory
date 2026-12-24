# The work item ledger

**One file per work item.** The directory listing is the list.

## Why

In an earlier project every work item was once appended to one file, at
one anchor near the top. Two open pull requests therefore collided on the same
lines every time, in a file whose content had nothing to do with either change:
six times in one day, about ten minutes each. Two files that are never the same
file cannot conflict, so that is the rule here from the start.

There is **no generated index**, on purpose. An index is one more file that
every pull request would edit, which is the problem this avoids.

## The file

A work item is a file here, named after the item in lower case, then a short
slug:

```
docs/backlog/sf-guard-1-the-guard.md
```

It starts with the item and its state:

```markdown
# SF-GUARD-1: the guard refuses any job move without its proof

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.
```

The state is one of `**OPEN.**`, `**DONE <date>.**`, `**PARKED.**` or
`**DECIDED.**`. Every OPEN item has a `## What it must prove` section: the test,
probe or sandbox run that shows the work is done (design rule 7: every part is
proven in the sandbox first).

## The open board is SHOWN, not stored

The board is built from the items and printed when somebody asks for it. A row
lives with the item it describes, as one line anywhere in its file:

```
> **Open board** | Stage 1: pieces | 10 | **SF-GUARD-1** | **The guard refuses a merge without proof for the exact commit** |
```

The fields are the section, the order within it (a whole number), the label
(the item's own ID, in bold), and the text of the row. The sections, in the
order the board prints them:

- `Waiting on the owner`
- `Stage 1: pieces`
- `Stage 2: flows`
- `Open work`
- `Assessed and recorded, not wanted yet`
- `Closed since this list was last checked`

Then:

```
./tools/Update-SfBoard.ps1
```

The board is printed, never committed: a committed board is a shared file that
every pull request edits. A line inside a fenced code block, like the ones on
this page, is an example and not a row.

`tests/unit/Ledger.Tests.ps1` fails when an item file does not name itself and
its state, when a board line is malformed or names a section the board does not
know, when two rows share a label, when an OPEN or PARKED item is not on the
board, when a DONE item still sits in an open section, or when an OPEN item does
not say what it must prove.

## Closing an item

In the same pull request that does the work:

- Change the status line to `**DONE <date>.** PR: <branch>.`
- Move the board line to `Closed since this list was last checked`, with order
  1, the date and one bold sentence of what changed:

  ```
  > **Open board** | Closed since this list was last checked | 1 | **SF-GUARD-1** | 2026-12-01. **The guard refuses a merge without proof.** |
  ```

- Append a section whose heading is exactly `## Done (<date>)`: what was built,
  the tests, the mutation checks ("N applied, N caught"), what was found on the
  way, and each new item filed for what was left out.
- Change each sentence that calls the item not finished: in `README.md`, the
  user guide, the agent guide and the lists of open work of
  `docs/architecture.md`. `tests/unit/DocumentState.Tests.ps1` fails on a link
  there to a closed item, and its message names the document and the line.

A gap left unfixed is its own new item file, with its board line, in the same
pull request. A "Left" note alone is not tracked.
