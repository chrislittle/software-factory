# SF-NO-PC-DEFAULT-1: the bootstrap's catalogue sets no PC work type on by default

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1, from the owner's decision of 2026-11-30 (SF-PC-WORKERS-DECISION-1). Kind: design, catalogue and code. SF-FLOWS-1 needs it.

> **Open board** | Stage 1: pieces | 49 | **SF-NO-PC-DEFAULT-1** | **A new install still sets the Claude builder and the Claude reviewers on the PC, where nothing starts them** |

## What it is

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

## What it must prove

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
