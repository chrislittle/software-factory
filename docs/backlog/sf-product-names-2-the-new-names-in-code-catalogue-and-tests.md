# SF-PRODUCT-NAMES-2: the code, the catalogue and the tests say the product names as the vendors write them now

**OPEN.** Filed 2026-11-29 by SF-PRODUCT-NAMES-1. Kind: code.

> **Open board** | Open work | 90 | **SF-PRODUCT-NAMES-2** | **Help texts, schema descriptions and prompts still say two old product names. The app and the bootstrap show the new ones** |

## What it is

SF-PRODUCT-NAMES-1 changed the words of the documents: CLAUDE.md, AGENTS.md,
`README.md`, `docs/design.md`, `docs/owner-actions.md`, the skills and the
saved agents.
Claude now writes "cloud scheduled task (formerly routine)", and GitHub writes
"Copilot cloud agent (formerly Copilot coding agent)". The sources and their
dates are in `docs/design.md` section 14.5.

These places still show the old names to the owner:

- the display values `name` and `product` in
  `src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json` and in
  `schemas/samples/work-types*.json` ("GitHub Copilot coding agent",
  "Claude Code routines"). The app and the bootstrap show these values;
- the messages of `src/SoftwareFactory/Private/bootstrap/BootstrapPlan.ps1`
  ("Copilot coding agent: Not known", "the Copilot coding agent in the
  assignees") and the other messages and help blocks in `src/` that say
  "routine";
- the schema `description` texts in `schemas/work-types.schema.json` and
  `schemas/target-settings.schema.json`;
- `src/routines/README.md` and `src/routines/coordinator.prompt.md`;
- the Open board lines and titles of open items, for example
  SF-COPILOT-AGENT-1 and SF-BOOTSTRAP-COPILOT-DETECT-1;
- the tests that match these texts (Registry, Bootstrap, InstallNovice and
  others).

Keep every identifier, catalogue key, label name, file name and JSON field:
`routines-coordinator`, `copilot-coding-agent`, `src/routines/`. A change of a
display value in the catalogue is not a schema change; check that with the
schemas-and-contracts skill before you build.

## What it must prove

- `tests/unit/ProductNames.Tests.ps1` reads the catalogue, the schema samples,
  `src/routines/` and `src/SoftwareFactory/` as well, and passes.
- The tests that matched the old messages match the new ones, and a mutation
  of each new message makes its test fail.
- The registry reader still reads a registry with the old display values: a
  Pester test.

## Part done 2026-12-31 (SF-APP-DESIGN-A-1)

The display values `name` and `product` of the catalogue and of the two
registry samples have the new names, and so have the messages of
`BootstrapPlan.ps1` about the Copilot cloud agent. No key, schema or script
reads those texts. A target from before this change keeps the old names in its
own `.factory/work-types.json` until its owner changes them. The rest of the list
above is still open.
