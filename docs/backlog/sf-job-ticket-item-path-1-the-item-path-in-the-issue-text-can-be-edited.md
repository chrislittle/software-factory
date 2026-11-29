# SF-JOB-TICKET-ITEM-PATH-1: the item file a job ticket names is bound to the job, and the job ticket writer names it

**OPEN.** Filed 2026-11-29 by SF-MERGE-PROOF-2. Kind: code.

> **Open board** | Stage 1: pieces | 15 | **SF-JOB-TICKET-ITEM-PATH-1** | **The merge proof takes the item version from the file the issue text names; that text can be edited** |

## What it is

Since SF-MERGE-PROOF-2, the merge proof reads the item's version from the
item file that the job ticket's text names (`docs/backlog/<file>.md`), on
main (design sections 4 and 8). Two gaps are left:

1. **The text can be edited.** Anybody with write access to the target can
   edit the issue text, and the author of the issue can too. An edit that
   names another item file, one with no version line, makes the item look
   like an item with no version. The guard then lets a later-version item
   merge. The merge proof does not check who wrote or edited the text.
   Possible binds: the pull request's changed files must hold the item file
   (the pull request closes it, design section 4), or the issue's author
   must be a trusted coordinator source and the text must not be edited
   after the job ticket was made (whether GitHub's issue events show a text
   edit is not measured).
2. **No writer names the path yet.** Design section 4 says the issue text
   names the item file. The sandbox job tickets do (issue 15 of
   `factory-sandbox`, recorded in `tests/fixtures/merge-proof/sandbox-control.json`).
   The intake code that makes job tickets is not built, and the coordinator's
   start records name the item ID only. A job ticket with no path gives a
   null version, and the guard refuses as Not known: safe, and stuck.

## What it must prove

- A Pester test: an item file that the pull request does not change (or
  whatever bind is chosen) gives a null version.
- A Pester test of the job ticket writer: its text holds the item file path
  in the form `Get-SfJobTicketItemPath` reads.
- A mutation check for the bind.
