# SF-JOB-TICKET-ITEM-PATH-1: the job ticket writer names the item file path in the issue text

**DONE 2026-12-16.** PR: feat/sf-intake-1-item-to-job-ticket. Filed 2026-11-29 by SF-MERGE-PROOF-2. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-JOB-TICKET-ITEM-PATH-1** | 2026-12-16. **Intake writes the item file path into each job ticket, and reads it back with the guard's reader** |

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

## Done (2026-12-16)

Closed by SF-INTAKE-1, in the same branch. The job ticket writer is
`New-SfJobTicketText` (`src/SoftwareFactory/Private/intake/Intake.ps1`). Its
text says that the item file `docs/backlog/<file>.md` is the spec of the
job. Before any write, the writer reads its own text back with
`Get-SfJobTicketItemPath`. A path that does not read back throws, so no job
ticket goes out that gives the guard a Not known version.

The path rule now lives in one function, `Get-SfItemPathsInText`
(`Private/mergeproof/MergeProofOwnerFields.ps1`). `Get-SfJobTicketItemPath`
and intake both call it.

Tests (`tests/unit/Intake.Tests.ps1`, Describe SF-JOB-TICKET-ITEM-PATH-1):
the text reads back to the path, and the title to the item ID; a path in a
folder under `docs/backlog`, or outside it, is refused; the one path rule
finds every path in a text. The merge proof tests (262) still pass on the
shared rule.

Mutation checks: 2 applied, 2 caught (M1 the path left out of the text; M2
the read-back check removed; the list of SF-INTAKE-1).

What stays as SF-MERGE-PROOF-2 left it: any account with write access can
edit the issue text, so the pull request must add or change the item file
that the text names.
