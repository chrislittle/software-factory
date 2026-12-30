# SF-REVIEWERS-OFF-PC-1: the reviewer and the security reviewer move off the owner's PC, to the hosts of the builders

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1, from its review. Kind: design and code (catalogue, samples, bootstrap).

> **Open board** | Open work | 130 | **SF-REVIEWERS-OFF-PC-1** | **The samples still set the Claude reviewers on the owner's PC, and no probe shows a reviewer on a builder host** |

## What is wrong

The owner set the goal on 2026-12-14 that no worker of any role runs on
the owner's PC by default, and that the PC runs only the app (design rule
2; section 7, Where builders run by default; SF-BUILDER-HOST-1). The
builders move off the PC in SF-BOOTSTRAP-PLAN-KEY-1. The reviewers do not
move in any item yet.

Every entry with `runsOn` `pc` and `on` true, read on 2026-12-14:

| File | Work type | Role | Moves in |
|---|---|---|---|
| `src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json` | Claude Code builder on the PC | builder | SF-BOOTSTRAP-PLAN-KEY-1 |
| `src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json` | GitHub Copilot CLI builder on the PC | builder | SF-BOOTSTRAP-PLAN-KEY-1 |
| `src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json` | Claude reviewer | reviewer | this item |
| `src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json` | Claude security reviewer | security reviewer | this item |
| `schemas/samples/work-types.json` | Claude Code builder on the PC | builder | SF-BOOTSTRAP-PLAN-KEY-1 |
| `schemas/samples/work-types.json` | GitHub Copilot CLI builder on the PC | builder | SF-BOOTSTRAP-PLAN-KEY-1 |
| `schemas/samples/work-types.json` | Claude reviewer | reviewer | this item |
| `schemas/samples/work-types.json` | Claude security reviewer | security reviewer | this item |
| `schemas/samples/work-types.copilot-only.json` | GitHub Copilot CLI builder on the PC | builder | SF-BOOTSTRAP-PLAN-KEY-1 |

The two Claude Security scans of the catalogue run in the owner's own
session (`runsOn` `owner-session`). The owner starts them, so they are not
workers that the factory starts on the PC.

While any of these is on, the relaxations of SF-BUILDER-HOST-1 do not
apply: Your actions 14 waits for the line Worker admin rights, action 15
applies, and the line Worker admin rights applies (design section 5, The
worker's token on the PC; section 13).

## What it must prove

- The design first: section 5 (Where the reviewer runs) and section 7 say
  the host of the reviewer and of the security reviewer by default, from
  the same three hosts as the builders: a GitHub-hosted runner, the
  builder-only runner pool of the owner, or Anthropic's cloud. A reviewer
  never runs on a runner that runs the target's CI.
- The identity rule of section 5 still holds: the reviewer's verdict comes
  from an identity that a builder cannot use. A probe in `factory-sandbox`
  shows it on the new host, with the result for each check.
- The catalogue and the samples set no reviewer and no security reviewer on
  the PC. A PC reviewer stays a choice of the owner, after the
  warning of SF-BOOTSTRAP-PLAN-KEY-1.
- A test reads the catalogue and fails on any entry with `runsOn` `pc` and
  `on` true, with a planted entry that proves it can fail.
- The demo data of the app (`tools/Update-SfAppDemo.ps1`) and every test
  that reads the catalogue or the samples.
- A schema change, if one is needed, bumps `schemaVersion` with an entry in
  `docs/schema-changes.md`.
- Pester tests and a mutation check for each rule.

## Note from SF-WORKTYPE-STARTER-SET-1 (2026-12-16)

The catalogue now sets the Claude reviewer and the Claude security reviewer
on the PC off, and marks both to prove. A new install sets on the Claude
cloud reviewer and the Claude cloud security reviewer instead, in
Anthropic's cloud. Their scripts are not built (SF-CLOUD-REVIEWERS-1). The
samples in `schemas/samples/` still set the PC reviewers on, and the design
part of this item (where a reviewer runs by default, and the identity
probe) is still open.

## Decision of the owner (2026-12-30)

The Claude reviews run in Anthropic's cloud: the Claude reviewer and the
Claude security reviewer. The owner decided it after a picture of where each
part of the factory runs. It is in design section 12. The scripts and the
prompts are built (SF-CLOUD-REVIEWERS-1), and no sandbox run measured them.

So the host question of this item is answered for Claude. Still open here:
the samples in `schemas/samples/`, which set the PC reviewers on (about 70
coordinator tests read the sample and its reviewer keys); the test
that fails on an entry with `runsOn` `pc` and `on` true; the identity probe
(SF-FIRST-RUN-SANDBOX-1 records the identity of each reviewer's record); and
the host of a GitHub Copilot reviewer.
