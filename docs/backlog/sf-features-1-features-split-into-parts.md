# SF-FEATURES-1: a feature is designed, split into child items, built in parallel and merged in order

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 2: flows | 20 | **SF-FEATURES-1** | **A larger item cannot yet be split into parts that several builders build** |

## What it is

Design section 4a. Intake sorts the size; a feature becomes a parent that does
not go to a builder. A planner writes the design into the parent; the owner
approves it in the app. The planner writes the child items (each its own file
and job ticket, a `> **Part of** | <PARENT-ID> |` line, its files, the
children it depends on, its size S or M, its tests); the owner approves the
split list once. Children build in parallel once their dependencies are built
and reviewed, and merge in dependency order, only in the feature's version.
Each merge leaves main working. A feature review runs after the last child.

## What it must prove

The sandbox proof of section 4a:

- one feature of 4 children, one depending on another and two on the same file;
- the design and the split approved in the app, each dialog with Cancel and
  Escape;
- children built on two work types at once;
- children that change the same file built one after another;
- every merge leaves the sandbox's tests passing;
- the release stays blocked until the last child and the feature review are
  done;
- Pester tests of the ordering rule (dependencies, same files, version), each
  with a mutation.

## Changed 2026-12-05 (SF-JOB-FACTS-1)

The size label is gone (design section 4, The job facts). Intake sorts the
scope: `scope:feature` for a feature, `scope:one-job` for one job. A child
item gets the scope one job and its own complexity, simple or complex, in
place of "its size S or M". The coordinator writes those labels for each
child item too (SF-ROUTE-INPUTS-1). Routing sends a feature to no builder:
the job waits for the owner until this item is built.
