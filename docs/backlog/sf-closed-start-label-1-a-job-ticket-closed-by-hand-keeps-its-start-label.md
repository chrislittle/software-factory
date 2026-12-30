# SF-CLOSED-START-LABEL-1: a job ticket that a person closes by hand can keep its start label

**OPEN.** Filed 2026-12-30 by SF-CLOUD-WORKER-NOISE-1. Kind: code.

> **Open board** | Open work | 162 | **SF-CLOSED-START-LABEL-1** | **A job ticket that a person closes before the worker starts keeps its start label** |

## What it is

The coordinator steps only open job tickets. When a person closes a job ticket
between the start label and the claim of the worker, no run removes the label
(design section 7, When the start label comes off). Each label that somebody
adds to the closed ticket later starts one cloud session. That session finds
no open job ticket and does nothing. So the cost is one session for each such
label, and no job moves wrong.

What to build: the coordinator run of the event `closed` removes the start
labels of that job ticket, and does nothing else for it.

## What it must prove

- A Pester test: the run of a closed job ticket removes its start labels and
  makes no other write to the ticket.
- A Pester test: a closed issue that is not a job ticket gets no write.
- A kill-resume test at the removal, and a mutation check for each rule.
