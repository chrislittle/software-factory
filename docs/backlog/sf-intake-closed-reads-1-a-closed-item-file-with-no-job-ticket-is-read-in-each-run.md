# SF-INTAKE-CLOSED-READS-1: a closed item file with no job ticket is read again in each run

**OPEN.** Filed 2026-12-16 by SF-INTAKE-1 (review, finding 6). Kind: design and code.

> **Open board** | Open work | 138 | **SF-INTAKE-CLOSED-READS-1** | **Intake reads a DONE item file with no job ticket again in each run, so a new item file can wait longer** |

## What is wrong

Intake reads at most 10 item files in one run: the files that no job
ticket names (design section 4, How intake makes a job ticket). The folder
list from GitHub does not say the state of a file. Only its first lines do.
So a DONE, PARKED or DECIDED item file with no job ticket is a file to read
in every run, and it never stops being one. Such files come from a backlog
that was there before the factory, or from items closed by hand.

What this does:

- Each run spends up to 10 reads on files that get no job ticket.
- A new OPEN item file waits until the start of the 10 files reaches it.
  The start moves with the hour (`Get-SfSweepOrder`). On the GitHub Actions
  host with no schedule, runs come from finished CI runs, not each hour, so
  no fixed count of runs is a bound.
- The run's line says how many files it did not read. It does not say that
  they wait, because most of them are closed.

The factory stores no state outside GitHub and the repository (CLAUDE.md
hard rule 3), and the coordinator uses REST only (design section 5), so
one call cannot read the text of every file of the folder.

## What it must prove

- Design section 4 first: how intake stops reading a closed item file
  with no job ticket. Candidates: the blob id of each file in the folder
  list, kept with the result of its last read in one comment that the
  coordinator writes; or the import of a backlog (SF-BOOTSTRAP-IMPORT-1)
  that marks each closed item.
- A test: a folder of 30 DONE files with no job ticket and one new OPEN
  file; the OPEN file gets its job ticket in the first or second run, and
  a run reads no DONE file whose blob id did not change.
- A mutation of the new rule, caught.
