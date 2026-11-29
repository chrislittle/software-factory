# SF-RETRY-OVERWRITE-1: a retried comment edit or label add can undo a change another writer made between the two calls

**OPEN.** Filed 2026-11-29 by SF-RETRY-1 (review). Kind: design and code.

> **Open board** | Open work | 86 | **SF-RETRY-OVERWRITE-1** | **A retried status comment edit can write over a newer status, and a second label add is not measured** |

## What it is

SF-RETRY-1 retries four kinds of call because each "gives the same result
when GitHub gets it twice" (design section 14.1): a GET, a label add, a
label removal and a comment edit. That is true only when nothing else
writes between the two calls. The review asked: the same result as of when?

- **A comment edit** (PATCH of the whole body). The first call can reach
  GitHub and then fail on the way back. Another writer (a second
  coordinator run, the owner's merge command) then writes a newer status.
  The retry writes the older body over it. The status comment is then
  older than the job.
- **A label add.** The first call adds the label, another writer removes
  it, and the retry adds it again. The job then carries a label that the
  other writer took away.
- **A second labeled event.** Whether a second add of a label that the
  issue already has makes GitHub send a second `labeled` event is not
  measured. A coordinator that wakes on that event could then run twice.

The lock (design section 5) holds one coordinator run per job, so the
first two cases need a writer that does not ask the lock. Which writers do
not ask it is part of this item.

## What it must prove

- A sandbox measurement in `factory-sandbox`: add a label that an issue
  already has, and record whether a second `labeled` event comes (the
  issue's timeline and the workflow runs it starts). The date and the
  answer go into design section 14.1.
- A design decision in section 14.1, made first: either the comment edit
  and the label add leave the safe list, or each retry reads first and
  writes only when the state is still the one the first call saw.
- Pester tests for the rule chosen: a comment edit whose first call fails
  after another writer changed the body does not write the older body.
- A mutation of each new rule fails a test.
