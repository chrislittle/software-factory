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
shared limit until the owner puts the entry back and sets it to off.

A job at Ready gets a reason that tells the owner to do that, but only while
a job ticket of the removed type has the label `factory:building`. The
coordinator counts that label. The PC command counts the start records with a
claim and no end record. They do not agree in this case:

1. A builder runs on a PC work type, with a claim.
2. The owner takes the type out of the registry and stops the job. The job
   ticket has the label `factory:stopped`, and no end record comes.
3. The coordinator counts no job on the removed type. It moves a new PC job
   to Building and writes its start record.
4. The PC command counts the claimed worker. The free places are Not known,
   and it starts nothing. Its report says so.

The new job stays at Building. Its status says that the builder runs, and
nothing on the job says the cause.

A start record of a removed type with no claim is another case. No PC command
started that worker, so it uses no place. Nothing can start it either, and it
gets no end record. Its job stays at Building with no cause on it.

Since SF-WORKER-TIME-LIMIT-1 that wait has an end: the worker of a removed
type gets the default time limit of 1440 minutes. After it, the job waits for
the owner. The reason names the time limit and not the removed type.

## What it must prove

- A decision first, in design section 7 (How the PC command works): what the
  command does for a claimed worker whose work type is not in the registry.
- A test: the report has one line for that worker, and the line says what the
  owner does.
- A test: a stopped job with that worker never reads as stopped on the PC.
- A test: with a stopped job that has a claimed worker of a removed type and
  no end record, a new PC job does not stay at Building with no cause. The
  job ticket says why it waits.
- A test: a job at Building whose start record names a removed type and has no
  claim does not stay there with no cause.
- A mutation check for each rule.
