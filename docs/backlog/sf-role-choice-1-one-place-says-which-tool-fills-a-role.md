# SF-ROLE-CHOICE-1: one place says which tool fills each role

**OPEN.** Filed 2026-11-28 by SF-REGISTRY-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 14 | **SF-ROLE-CHOICE-1** | **The registry is the one place that says which tool fills a role; the settings file and design section 9 do not match yet** |

## Decided (2026-11-29)

The coordinating session decided: the work-type registry is the ONE place
that says which tool fills each role. The settings branch (SF-SETTINGS-1)
removes its `roles` field. SF-REGISTRY-1 changed design section 3a to say so.
Design section 9 still lists "which tool fills each role" in the settings
file; the settings branch changes that line. This item stays open until the
test below exists.

## What it is

Design section 9 puts "which tool fills each role (section 3a)" in the
per-target settings file (SF-SETTINGS-1). SF-REGISTRY-1 gives every choice of
every role its own entry in the work-type registry, with `on`, `proof` and
`ownerAcceptsUnproven`. The routing and the bootstrap's role check read the
registry.

If the settings file also says which tool fills a role, the factory decides
one thing in two places (AGENTS.md section 1, item 7). Then the settings file
can say "Claude Security" while the registry has that entry off, and the
coordinator and the app can read different answers.

The registry holds on, off and proof for every choice. The settings file
holds only facts that are not a choice of tool (the target's CI runners,
risky paths, release workflows).

## What it must prove

- `docs/design.md` names one file that says which tool fills each role.
- A test reads both samples and fails when the settings file and the
  registry both say which tool fills one role.
- The bootstrap's role check (`Test-SfRegistryRoles`) and the app read the
  same file.
