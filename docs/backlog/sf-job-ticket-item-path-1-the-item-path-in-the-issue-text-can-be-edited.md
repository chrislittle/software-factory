# SF-JOB-TICKET-ITEM-PATH-1: the job ticket writer names the item file path in the issue text

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-2. Kind: code.

> **Open board** | Stage 1: pieces | 15 | **SF-JOB-TICKET-ITEM-PATH-1** | **No job ticket writer names the item file path yet, so the version of a real job is Not known** |

## What it is

Since SF-MERGE-PROOF-2, the merge proof reads the item's version from the
item file that the job ticket's text names (`docs/backlog/<file>.md`), on
main (design sections 4 and 8). The fix round of SF-MERGE-PROOF-2 bound that
file to the pull request: the pull request must add or change it, or the
version is Not known. So an edit of the issue text that names another item
file no longer steers the version check.

One gap is left. Design section 4 says the issue text names the item file.
The sandbox job tickets do (issue 15 of `factory-sandbox`, recorded in
`tests/fixtures/merge-proof/sandbox-control.json`). The intake code that
makes job tickets is not built, and the coordinator's start records name the
item ID only. A job ticket with no path gives a null version, and the guard
refuses as Not known: safe, and stuck.

## What it must prove

- A Pester test of the job ticket writer: its text holds the item file path
  in the form `Get-SfJobTicketItemPath` reads.
- A mutation check: the path left out of the text, and the test fails.
