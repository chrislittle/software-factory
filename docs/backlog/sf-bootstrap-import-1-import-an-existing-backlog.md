# SF-BOOTSTRAP-IMPORT-1: after the owner approves, one import pull request writes an item file for each entry of an existing backlog

**OPEN.** Filed 2026-11-28 by SF-BOOTSTRAP-1. Kind: code and sandbox run.

> **Open board** | Stage 1: pieces | 22 | **SF-BOOTSTRAP-IMPORT-1** | **The bootstrap lists an existing backlog for import, but nothing imports it yet** |

## What it is

Design section 13, "An existing backlog in another format". SF-BOOTSTRAP-1
lists the entries: each file in `docs/backlog` that is not in the factory's
item format, and each open issue that has no `factory:` label. It skips an
entry that an item file already names in a `> **Imported from** | <source> |`
line. Your actions asks the owner to approve the import.

Nothing makes the import yet. When the owner approves, one import pull
request writes one item file for each entry, in the factory's format, with
the `> **Imported from** |` line that links back to the source. When the
entry is a GitHub issue, intake uses that issue as the job ticket and makes
no second issue.

Open questions for the build: where the owner's approval is read from (a
label on an issue, or a parameter of the command), and what ID each imported
item gets (a prefix the owner names, or one the bootstrap makes from the
repository name).

## What it must prove

- Pester tests of the pure part: from the import list, the planned item
  files (one per entry, each one the factory's item format and accepted by
  `Test-SfItemFileFormat`, each with its source link); a second run imports
  nothing twice.
- An issue entry keeps its issue as the job ticket: no second issue.
- In `factory-sandbox`: a backlog of other-format files and a set of issues,
  each imported once, and intake sorts each.
