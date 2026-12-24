# SF-REGISTRY-REMOVE-2: the PC command does not read or stop a worker whose work type is not in the registry

**OPEN.** Filed 2026-12-24 by SF-REGISTRY-REMOVE-1. Kind: code.

> **Open board** | Open work | 60 | **SF-REGISTRY-REMOVE-2** | **If the owner takes a PC work type out of the registry, nothing reads or stops its running workers** |

## What it is

`Get-SfPcWorkerJobPlan` acts only on a start record whose work type is a PC
entry of the registry. The status and stop scripts of a worker are named by
that entry. If the owner takes the entry out while its worker runs:

- the PC command runs no status script and no stop script for the worker,
  also when the owner stops the job;
- a worker that ends with no end record never gets the end record `failed`;
- the report of the command has no line for the worker.

SF-REGISTRY-REMOVE-1 counts such a builder, so no limit is passed. A builder
that ended with no end record still counts. Then no PC builder starts on the
shared limit until the owner puts the entry back and sets it to off. The
reason on the job tells the owner to do that.

## What it must prove

- A decision first, in design section 7 (How the PC command works): what the
  command does for a claimed worker whose work type is not in the registry.
- A test: the report has one line for that worker, and the line says what the
  owner does.
- A test: a stopped job with that worker never reads as stopped on the PC.
- A mutation check for each rule.
