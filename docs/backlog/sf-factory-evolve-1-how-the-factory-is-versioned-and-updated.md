# SF-FACTORY-EVOLVE-1: the design says how the factory itself is versioned and how each target gets a new version

**DONE 2026-12-04.** PR: docs/sf-factory-evolve-1. Filed 2026-12-03 from an owner question. Kind: design.

> **Open board** | Closed since this list was last checked | 1 | **SF-FACTORY-EVOLVE-1** | 2026-12-04. **The design now says how the factory takes a version, what a release holds, how a target names its release, and how an agent updates a target in one pull request that the guard checks.** |

## What it is

The owner said on 2026-12-03: "nothing is captured about how to update
software factory or version it as it evolves".

Today:
- the module version is 0.1.0, and the factory has no releases
  (SF-FACTORY-RELEASES-1);
- the README's "Update the factory" section gives manual Git steps;
- a target keeps its first coordinator workflow (SF-ACTIONS-WORKFLOW-UPDATE-1);
- the Claude Code coordinator reads the factory's `main` at each run, so a
  target gets every change at once, with no version pin;
- a schema change bumps `schemaVersion` (hard rule 1), but nothing moves a
  target's settings file or work-type registry to the new version, except
  the one move to settings version 2 in the bootstrap.

## What it must prove

- A docs/design.md section, "How the factory changes", that says:
  - how the factory takes a version number, and which change bumps which
    part;
  - what a release holds (tag, change log, the schema versions it reads);
  - how a target pins a version, and how it learns that a newer one exists
    (for example a judgement question in the app);
  - how a target's settings file, registry, workflow files, rule files and
    start scripts move to the new version, by an agent, in one pull request
    that the guard checks like any job;
  - what happens when a target runs an older version than its files need
    (a refusal, never a guess);
  - that the factory's own changes go through the same three loops.
- SF-FACTORY-RELEASES-1 and SF-ACTIONS-WORKFLOW-UPDATE-1 point to the
  section.
- An item for each part that is not built.
