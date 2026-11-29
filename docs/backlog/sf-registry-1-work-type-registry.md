# SF-REGISTRY-1: the work types are entries in one registry, so adding or removing one changes nothing else

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 1: pieces | 13 | **SF-REGISTRY-1** | **The work types are not yet entries in a registry, so routing cannot choose between them** |

## What it is

Design section 7 and design rule 9. One registry; each entry has its key,
name, product, model, where it runs, what it can do, its CI runners, its limit
and the reason, what pays for it, on or off, and three scripts (start, status,
stop). A schema (`work-types`, hard rule 1) and a reader.

Routing (first match wins; a type that is off is skipped): a tool only the PC
has, a local suite run or a risky path goes to a PC builder that is on; size S or M
with no risky path goes to the Copilot coding agent, then the Claude cloud
builder; anything else goes to a PC builder. Only builders have a limit.

## What it must prove

- The schema and a sample with the work types of design section 7.
- One test for each routing rule, and one for each rule when its first choice
  is off.
- A type that is off gets no new job, and its running jobs are not stopped.
- A job that only a PC builder can take waits while the PC builders are off,
  and says why.
- A builder limit is never passed: with the limit reached, the next job waits.
