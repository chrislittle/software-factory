# SF-NO-PC-DEFAULT-1: the bootstrap's catalogue sets no PC work type on by default

**DONE 2026-11-30.** PR: fix/sf-pc-choice-1-undo-no-pc-default. Withdrawn by SF-PC-CHOICE-1: nothing was built. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: design, catalogue and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-NO-PC-DEFAULT-1** | 2026-11-30. **Withdrawn: the owner did not take the PC work types out of the catalogue, so the catalogue stays as it is** |

## Done (2026-11-30)

Withdrawn. Nothing was built, and the catalogue is not changed.

- **The reason.** This item came from a wrong reading of what the owner
  said on 2026-11-30: "the goal is total automation so why would I press
  something". SF-WORKTYPE-SCRIPTS-1 read it as a decision against PC work
  types in the catalogue. The owner then said: "local coding is fine. its a
  choice". So a work type on the PC is a valid choice, and the catalogue
  keeps its PC work types. What the owner wants is that nothing is pressed
  to start a worker.
- **What holds the need now.** SF-WORKER-START-PC-1 starts the PC workers
  with nothing pressed (SF-PC-WORKERS-DECISION-1). SF-FLOWS-1 needs it
  again.
- **Tests and mutation checks.** None: the item changed no code. 0 applied,
  0 caught.
- **New items.** None from this item. SF-PC-CHOICE-1 holds the correction.

The text below is the item as it was filed. It is kept as the record, and
it is not the design.

## What it was

The owner decided on 2026-11-30: the factory runs with nothing pressed by
hand and with the PC not needed, so the PC is not a default place (design
rule 2; section 7, How a worker starts). The bootstrap's catalogue
(`src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json`) still
sets these on with `runsOn` `pc`: the Claude Code builder on the PC, the
GitHub Copilot CLI builder on the PC, the Claude reviewer and the Claude
security reviewer. SF-WORKTYPE-SCRIPTS-1 did not change the catalogue.

What changes:

- No entry with `runsOn` `pc` is on by default. An owner sets one on
  knowingly.
- The Claude builder that is on by default is the Claude cloud builder.
- The Claude reviewer and the Claude security reviewer default to
  `anthropic-cloud`. Design section 7 marks a reviewer in a cloud scheduled
  task (formerly a routine) as to prove, in the review bake-off: this item
  says what the proof value of these entries is, and what the bootstrap
  does while they are to prove.

## What it had to prove, as filed

- The design first: section 7 (the work type table, the routing text and
  How a worker starts) and section 13 say the new defaults. Routing sends a
  risky path, a tool only the PC has and a local suite run to a PC builder
  today: the design says what such a job does when no PC builder is on.
- The catalogue entries, the samples in `schemas/samples/`, the demo data
  of the app (`tools/Update-SfAppDemo.ps1`) and each test that reads them.
  A schema change, if one is needed, with its `schemaVersion` bump.
- A test: a plan of the bootstrap for each `-Tools` choice has no entry
  that is on with `runsOn` `pc`, and still has a choice for each role, or
  stops and names the role.
- The words of the bootstrap's Your actions ("Confirm the PC work types")
  and of the readiness check for a target with no PC work type.
- A mutation check for each rule.
