# SF-ROUTE-PIN-1: the owner sets the work type of one job

**OPEN.** Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Stage 1: pieces | 16 | **SF-ROUTE-PIN-1** | **A job whose work type label names a type that cannot take it waits with a false reason** |

## What it is

Design section 7, last sentence: "The owner can change the work type of one
job in the app." SF-REGISTRY-1 built routing (`Select-SfWorkType`) from the
registry and the job's facts only. It has no input for the owner's choice, so
the coordinator would send the job where the rules say.

The owner's choice is a `worker:<type>` label that the owner sets on the job
ticket (design section 4). Routing must then use that type when it is on and
can take the job, keep its limit, and say why when it cannot.

## What SF-ROUTE-1 built (2026-11-29)

The coordinator routes only a job at Ready with no `worker:<type>` label. A
label that is on the job is never replaced, whoever set it, and the builder of
that type starts (`tests/unit/StepTable.Tests.ps1` and
`tests/unit/Coordinator.Tests.ps1`, the SF-ROUTE-1 Describes). So the first
test below is there.

What is left: the step table at Ready reads the label's type through
`Test-SfBuilderRoom` only. A type that is off or not accepted gives "No
builder of this work type has room.", and a type that is not in the registry
gives "Not known: the coordinator could not count the free builders." Both
sentences are false for those cases. A type that cannot take the job (its
canDo) starts anyway.

## What it must prove

- A test: with the owner's choice set, routing gives that type even when the
  rules give another (done by SF-ROUTE-1).
- A test for each case where the choice cannot be used: the type is off, it
  is not in the registry, it cannot take the job, or it is at its limit. Each
  gives a plain reason, and the job waits for the owner.
- The choice never passes a builder limit.
- A pinned type is checked against the place rule of a risky job
  (`Get-SfRiskyJobPlace`), not only against its `canDo`. A risky job pinned
  to a builder at another place waits for the owner, with a test
  (SF-ROUTE-BUILDER-HOST-1, review round 1). Done by SF-ROUTE-RISK-LABEL-1
  (2026-12-16): each builder start of a job with a `risk:` label reads the
  place of its work type (`Get-SfRiskyBuilderPlaceWords`), also at Ready,
  and `StepTable.Tests.ps1` holds the test.
