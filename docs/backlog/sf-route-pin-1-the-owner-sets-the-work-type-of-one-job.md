# SF-ROUTE-PIN-1: the owner sets the work type of one job

**OPEN.** Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Stage 1: pieces | 16 | **SF-ROUTE-PIN-1** | **The owner cannot yet send one job to a work type that routing did not choose** |

## What it is

Design section 7, last sentence: "The owner can change the work type of one
job in the app." SF-REGISTRY-1 built routing (`Select-SfWorkType`) from the
registry and the job's facts only. It has no input for the owner's choice, so
the coordinator would send the job where the rules say.

The owner's choice is a `worker:<type>` label that the owner sets on the job
ticket (design section 4). Routing must then use that type when it is on and
can take the job, keep its limit, and say why when it cannot.

## What it must prove

- A test: with the owner's choice set, routing gives that type even when the
  rules give another.
- A test for each case where the choice cannot be used: the type is off, it
  is not in the registry, it cannot take the job, or it is at its limit. Each
  gives a plain reason, and the job waits for the owner.
- The choice never passes a builder limit.
