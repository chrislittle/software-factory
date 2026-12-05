# The backlog

**One file per backlog item.** The Software Factory works this backlog. The
item file is the spec. The job ticket (a GitHub issue) carries the state.

## The file

An item is a file in this folder, named after the item ID in lower case, then
a short slug:

```
docs/backlog/app-12-export-the-report.md
```

It starts with the item ID, one plain sentence, and the state:

```markdown
# APP-12: export the report as a file

**OPEN.** Filed 2026-01-01. Kind: code.
```

- The ID is upper case letters, digits and dashes, and ends in a number.
- The state is one of `**OPEN.**`, `**DONE <date>.**`, `**PARKED.**` or
  `**DECIDED.**`.
- Every OPEN item has a `## What it must prove` section: the test that shows
  the work is done.

## The lines the factory writes

- When a builder takes an item, its pull request adds `> **Factory** | #<issue> |`.
- The version the item goes into: `> **Version** | 1.2.0 |`.
- An item imported from another backlog keeps a link to its source:
  `> **Imported from** | <source> |`.

## The lines routing reads

The coordinator chooses the work type of a job from two lines of its item
file and the job facts of its job ticket: one `scope:` label (`scope:one-job`
or `scope:feature`), one `complexity:` label (`complexity:simple` or
`complexity:complex`), and `risk:risky` for a risky job. If a line, the
scope label or the complexity label is missing, the job waits for the owner. A feature goes to no builder:
it waits for the owner.

- The files or folders the item changes, as plain paths from the root of the
  repository (no patterns, no spaces, no `..`). A folder that holds a risky
  path, or a path under a risky folder, makes the job risky:
  `> **Paths** | src/report.ps1, tests/report.Tests.ps1 |`.
- What the job needs beyond a cloud builder: `> **Needs** | none |`, or
  `pc-tools` (a tool that only the PC has) and `local-suite` (a local suite
  run): `> **Needs** | pc-tools, local-suite |`.

## Closing an item

The pull request that does the work closes the item:

- The status line becomes `**DONE <date>.** PR: <branch>.`
- A section `## Done (<date>)` says what was built and how it was tested.

A gap that is not fixed becomes its own new item file.
