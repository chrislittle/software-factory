# SF-QUICK-START-1: Your actions and a quick start tell a stranger how to make the coordinator

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: documents and code.

> **Open board** | Open work | 84 | **SF-QUICK-START-1** | **No step tells a new owner how to make the coordinator, and the routine form adds every connector** |

## What it is

The review found that no step tells a stranger to make the coordinator. The
routine form on claude.ai includes every connector by default (measured,
design section 5).

- The bootstrap's Your actions get one line for the chosen coordinator host:
  for a routine, the exact prompt file (`src/routines/coordinator.prompt.md`),
  the triggers, and "remove every connector"; for the GitHub Actions host,
  the workflow the bootstrap wrote (SF-ACTIONS-HOST-1).
- `README.md` gets a quick start of at most 12 lines, with the one install
  command (design section 14.6).

It needs SF-COORDINATOR-1 merged first.

## What it must prove

- A Pester test: a bootstrap plan with the routine coordinator on has the
  Your actions line with the prompt file and "remove every connector".
- The quick start has at most 12 lines: a test counts them.
- A person who has not seen the factory makes the coordinator from these
  lines alone in `factory-sandbox-new`.
