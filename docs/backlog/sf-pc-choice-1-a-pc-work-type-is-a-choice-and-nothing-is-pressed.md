# SF-PC-CHOICE-1: a work type on the PC is a valid choice, and the owner presses nothing to start a worker

**DONE 2026-11-30.** PR: fix/sf-pc-choice-1-undo-no-pc-default. Filed 2026-11-30 from the owner's correction. Kind: design and items, no code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-CHOICE-1** | 2026-11-30. **The design no longer takes the PC work types out of the catalogue: a Claude Code Desktop scheduled task starts the PC workers, and the owner presses nothing** |

## What it is

SF-WORKTYPE-SCRIPTS-1 recorded an owner decision of 2026-11-30 as "the PC
is not a default place". That was a wrong reading. It filed
SF-NO-PC-DEFAULT-1 to take the PC work types out of the bootstrap's
catalogue, made SF-WORKER-START-PC-1 optional, and dropped the owner's
choice for the Copilot cloud agent.

What the owner said on 2026-11-30:

- "the goal is total automation so why would I press something"
- "local coding is fine. its a choice"
- "make sure you are using AI based tasks. that's all. no windows task
  scheduler junk"
- "as this could be on a mac for example"

So the owner wants that nothing is pressed by hand. A work type on the PC
is a valid choice, and the catalogue stays as it is. A part that starts on
a schedule is a scheduled task of Claude, never Windows Task Scheduler. The
owner's computer can run Windows or macOS. The owner leaves the technical
design to the maintainer.

## What it must prove

- `docs/design.md` holds the corrected decision with the date and the
  quotes: design rule 2, section 5, section 7 (How a worker starts),
  section 12 and section 13.
- No item and no document still says the wrong reading as a present fact.
- The Ledger, CopilotInstructions and FactoryWords tests pass, and the
  full suite passes.

## Done (2026-11-30)

**What changed.** Documents only. No code, no schema and no test changed.

- `docs/design.md`:
  - Design rule 2 says that a work type on the PC is a valid choice, that
    the catalogue keeps its PC work types, and that the owner presses
    nothing to start a worker. It says that the PC is the owner's computer,
    with Windows or macOS.
  - Section 7 (How a worker starts) holds the four quotes and what they
    decide. It holds the maintainer's decision, marked as not an owner
    decision: one local scheduled task of Claude Code Desktop runs one
    command of the factory module. It cites the Desktop scheduled tasks
    page for each fact, with what the interval means for the wait of a PC
    job. It says why this is not the PC coordinator that section 5 rejects.
  - Section 5 points from the rejected PC coordinator to that text.
  - Section 12 records both decisions, and choice A for the Copilot cloud
    agent.
  - Section 13 adds the Your actions line for the Desktop task, marked as
    not built.
- SF-PC-WORKERS-DECISION-1: decided by the maintainer. Choices B (Windows
  Task Scheduler) and D (a self-hosted runner) are recorded as rejected by
  the owner, with the quote.
- SF-NO-PC-DEFAULT-1: withdrawn, with the reason.
- SF-WORKER-START-PC-1: SF-FLOWS-1 needs it again. It is back in Stage 1:
  pieces, at 49. Its "What it must prove" adds the Desktop task, a sandbox
  run with nothing pressed, and the facts that are not verified.
- SF-COPILOT-AGENT-START-DECISION-1: DECIDED, choice A.
  SF-COPILOT-AGENT-START-PROBE-1 stays open, optional, in Open work.
- The sibling places that SF-WORKTYPE-SCRIPTS-1 changed for the wrong
  reading are put back: SF-COPILOT-AGENT-1, SF-COPILOT-CLI-1,
  SF-MODEL-CHOICE-1, SF-REVIEWER-RULES-CHECKOUT-1, SF-WORKER-START-CLOUD-1,
  SF-WORKER-START-GITHUB-1, SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 and the Done
  section of SF-WORKTYPE-SCRIPTS-1. That Done section had a note about what
  routing does when no PC builder is on. The note is gone: a PC builder is
  on, as before.
- The user guide, `docs/architecture.md` and the source hold no text of the
  wrong reading. The two code changes of that commit (the last sentence of
  the readiness line, and the highest job number) came from a review
  finding, not from the reading. They stay.

**Windows-only assumptions.** A search of the design, the user guide and
the items for the path that starts a worker found two: Windows Task
Scheduler as a choice, and a PowerShell window that the owner starts. Both
are gone from the design. The script paths of the catalogue are `.ps1`
files with forward slashes. No code change was needed, so no item was filed
for one.

**Tests.** None added: no code changed. Ledger, CopilotInstructions and
FactoryWords pass. The full suite passes: 3179 Pester tests and the node
tests, 0 failed.

**Mutation checks.** 0 applied, 0 caught: the item adds no rule in code.

**Facts with no source** (each is marked in the design or in an item):

- That the Claude Desktop app opens by itself when the owner signs in to
  the computer. Neither page says so. Not verified (SF-WORKER-START-PC-1).
- That a local scheduled task runs on macOS. The page names no operating
  system. Not measured (SF-WORKER-START-PC-MAC-1).
- That a worker which the command started still runs after the session of
  that run ends. Not verified (SF-WORKER-START-PC-1).
- What one run of the Desktop task uses of the owner's plan. Not measured
  (SF-WORKER-START-PC-1).
- The Desktop page was read to its first 100000 characters only.
- The date of the owner's first choice of A for the Copilot cloud agent.
  The item records the choice on 2026-11-30, the day of the correction.

**New items.** SF-WORKER-START-PC-MAC-1: the part that starts the PC
workers runs once on macOS.
