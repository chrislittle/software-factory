# SF-WORKER-START-CLOUD-1: the cloud scheduled task of a Claude cloud work type runs its start script for its own start record

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code and sandbox run. SF-FLOWS-1 needs it.

> **Open board** | Stage 1: pieces | 50 | **SF-WORKER-START-CLOUD-1** | **A start record for the Claude cloud builder starts nothing, because no cloud scheduled task reads it** |

## What it is

The owner decided on 2026-11-30 (SF-CLOUD-WORKER-START-DECISION-1): the
GitHub trigger on issue events starts a cloud worker, not the API trigger.
The owner also decided that the PC is not a default place
(SF-PC-WORKERS-DECISION-1). So the Claude builder and the Claude reviewers
default to this place after SF-NO-PC-DEFAULT-1, and the end to end run of
SF-FLOWS-1 needs this item. SF-REVIEWER-RULES-CHECKOUT-1 builds the
reviewer's and the security reviewer's start script for this place.

Design section 7 (How a worker starts), the place `anthropic-cloud`. This
item builds the fixed prompt of a cloud worker task (in `src/routines/`),
and the start, status and stop scripts of the Claude cloud builder as
templates for SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1. The prompt holds no job
details. SF-CLOUD-BUILDER-1 measured that a cloud scheduled task (formerly a
routine) can build one item.

## What it must prove

- The run chooses the start record by its author, and starts nothing for a
  start record with its end record, or for another work type.
- Two events at once do not start two workers for one start record.
- The race of design section 7: a run that reads the job ticket before the
  start record is there. Measure it, and build the answer (for example a
  label that the coordinator writes after the start record, as the wake
  label of section 14.4).
- Whether an issue trigger can have a filter (not verified).
- A reviewer in a cloud scheduled task is to prove (design section 7, the
  review bake-off). Whether its run can start in a checkout of the rules
  commit is not verified (SF-REVIEWER-RULES-CHECKOUT-1).
- The count of runs for one job from Ready to Merged, against the spend
  limit (SF-SPEND-LIMIT-1).
- How the run gets PowerShell (the "Default" environment has none), as
  SF-ROUTINE-PWSH-1 does for the coordinator.
- What the stop script can do: no documented call stops a session (not
  verified).
- A mutation check for each rule.
- One sandbox run: a job from Ready to a pushed branch with the PC off.
