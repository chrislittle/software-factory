# SF-STATUS-NO-ITEM-1: a job ticket whose title gives no item ID waits for the owner with no reason the owner can read

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code.

> **Open board** | Open work | 36 | **SF-STATUS-NO-ITEM-1** | **A job ticket with no item ID in its title waits for the owner, and its status comment says nothing** |

## What it is

The coordinator reads the backlog item ID from the job ticket's title
(`<ITEM-ID>: <words>`, SF-COORDINATOR-1). The job-status schema requires the
item ID, so with no ID the status document cannot be written. The step
table then makes the job wait for the owner (the needs-owner label), but no
status comment says why: the owner sees the label and no reason.

The reason has to reach the owner some other way: for example a plain
comment from the coordinator, or the item ID read from the issue text that
names the item file (design section 4).

## What it must prove

- A Pester test: a job ticket with no item ID in its title gets a sentence
  the owner reads, "Not known: the job ticket names no backlog item.", and
  no worker starts.
- A mutation of the new rule makes that test fail.
