# SF-ROUTE-OWNER-STEP-1: a reason that waits for the owner does not say to remove the label

**OPEN.** Filed 2026-12-24 by SF-ROUTE-PIN-1. Kind: code.

> **Open board** | Open work | 150 | **SF-ROUTE-OWNER-STEP-1** | **The owner accepts a work type as the reason says, and the job still does not start, because the reason does not say to remove the label `factory:needs-owner`** |

## What it is

A job that waits for the owner has the label `factory:needs-owner`. It goes on
only after the owner removes that label. The independent review of
SF-ROUTE-PIN-1 found reasons that do not say so:

- **Routing with no usable type** (`Select-SfWorkType`). The reason says "To
  start the job, the owner accepts it, or its probe passes." The owner accepts
  the type, and the job still waits.
- The other reasons of routing that wait for the owner: no work type can take
  the job, no work type at an allowed place, and each "Not known" reason of
  `Select-SfWorkType` and `Get-SfJobRouteFacts`.
- **The place rule of a risky job after Ready**
  (`Get-SfRiskyBuilderPlaceWords`). The reason says to replace the work type
  label only. The check of the work type label adds the step for its own use.

`Get-SfRoomNotKnownText` and `Get-SfWorkTypeLabelAnswer` already have the
words: "Then remove the label factory:needs-owner from the job ticket."

This was there before SF-ROUTE-PIN-1, so that item did not change it.

Since SF-OWNER-LABEL-RULE-1, a label change counts only by who made it. The
review after that merge found two more points in the words:

- "Replace the label" and "remove the label" do not say that the owner must do
  it on the GitHub page. A change through Claude or another account does not
  count, and the job waits again with the reason of the label rules.
- One status comment can give the label two names: "Waits for the owner" and
  `factory:needs-owner`.

## What it must prove

- Each reason that asks for a label change says that the owner does it on the
  GitHub page. One status comment uses one name for the label.
- Each reason of routing that waits for the owner says to remove the label
  `factory:needs-owner`. A reason that does not wait for the owner does not.
- A coordinator test for a type that is not accepted, with no work type label:
  the owner does what the reason says, and one builder starts.
- The same test for a risky job at Building whose builder runs at a place that
  takes no risky job.
- The check of the work type label does not say the step two times.
- Each reason still fits in the status comment (1000 characters), also with a
  registry that has long names.
