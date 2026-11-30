# SF-WORKTYPE-SCRIPTS-1: the start, status and stop scripts that each registry entry names exist and are checked

**OPEN.** Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Stage 1: pieces | 19 | **SF-WORKTYPE-SCRIPTS-1** | **The registry names a start, status and stop script for each work type, but none of them exists yet** |

## What it is

Design section 7: each work type has three scripts (start, status, stop). The
schema `work-types` (SF-REGISTRY-1) requires the three paths in each entry,
and the sample names `.factory/work-types/<key>/start.ps1` and the two
others. No script exists, and nothing checks that a path in the registry
points to a script. The coordinator would then fail when it starts a worker,
not when the registry is written.

Each work-type item builds its own scripts (SF-COPILOT-AGENT-1,
SF-CLOUD-BUILDER-1, SF-COPILOT-CLI-1, and the reviewer and decider items).
This item is the common part: one contract for what each script takes and
returns, and a check that every entry that is on has its three scripts.
The reviewer's start script starts Claude Code in a checkout of the rules
commit of its start record: SF-REVIEWER-RULES-CHECKOUT-1 builds that part.

## What it must prove

- One contract (inputs, output, exit codes) for the start, status and stop
  scripts, with a schema for the output (hard rule 1).
- A test: a registry entry that is on and whose script is missing is refused
  by name, before any job starts.
- The bootstrap (SF-BOOTSTRAP-1) writes the scripts of the work types that
  are on.
