# SF-ROUTE-PIN-1: the owner sets the work type of one job

**DONE 2026-12-24.** PR: fix/sf-route-pin-1-the-true-reason-for-the-wait. Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTE-PIN-1** | 2026-12-24. **A job whose work type label names a type that cannot take it waits with the true reason, and the reason gives the step that starts the job.** |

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

## Done (2026-12-24)

What was still wrong, on main at 98f4fb2: a type that was off or not accepted
gave "No builder of this work type has room.". A type outside the registry
gave "Not known: the coordinator could not count the free builders.". A type
whose `canDo` does not hold a need of the job started.

What changed:

- The coordinator checks the work type label at Ready
  (`Get-SfWorkTypeLabelAnswer`, `registry/WorkTypeLabelCheck.ps1`; design
  section 7, The check of the work type label). The step table reads the
  answer before the place and the room. Any answer but "can" makes the job
  wait with the reason, and no builder starts. The label stays. (Which wait is
  for the owner: the Fix round section below.)
- The facts and the words are routing's own: the Needs line, the Paths line,
  a `risk:` label, the place rule, and the words for off, not proven and not
  built. Three parts of routing became functions that both use
  (`Get-SfItemNeeds`, `Get-SfWorkTypeStopFact`, `Get-SfWorkTypeStartAction`).
- The coordinator reads the item file for a job with a label only when the
  type leaves a need open. A PC builder that can take every job starts with no
  more reads, as before.
- A fact that nobody could read is Not known, with its cause. A read that
  GitHub did not answer is a failed read, as for routing.

What is different now for the owner:

- A Ready job of a type that is only off waits and goes on by itself when the
  type is on again, as before. Its reason is now true.
- A label set by hand for a type that cannot take every job needs an item file
  that the factory can read. Before, the builder started with no such file.

A type at its limit still waits for a free place, and not for the owner: the
sentence about the room is true there, and the job goes on by itself. This
differs from the list above ("Each ... waits for the owner"). A type that is
only off, or that is not built, differs from the list too (the Fix round
section below).

Tests: `tests/unit/WorkTypeLabel.Tests.ps1` (36), 7 more in
`StepTable.Tests.ps1`, and 6 more in `Coordinator.Tests.ps1`. Four of those
run each case from GitHub's answers, and stop the run before each write. The
fixtures of the cloud builder and the Copilot cloud agent in
`Coordinator.Tests.ps1` now have an item file, because the check reads it.

Mutation checks: 34 applied, 34 caught. 23 in the check (each cause, each
unread fact, the order of the causes, the cut of the name), 6 in the step
table and its reader of the answer, 2 in the shared parts of routing, and 3 in
the read of the item file.

Not built, as its own item: SF-ROUTE-PIN-PLACES-1 (the setting `complexity`
and the `scope:` label for a label set by hand).

## Fix round (2026-12-24)

The independent review said FIX FIRST. Each finding and its outcome:

1. **Each "cannot" answer set `factory:needs-owner`, and no reason said to
   remove it.** A type set off and then on again left the job with no builder.
   On main the same job started. Fixed. The decision, in design section 7:
   - A type that is only off gives the plain wait of routing, with the true
     reason. The job goes on by itself when the type is on.
   - A type that is not built gives a plain wait too. Routing does the same,
     because no owner can accept such a type. The owner can still replace the
     label, and the reason says so. The job then starts with no other step.
   - Each other cause waits for the owner. Its reason also says to remove the
     label `factory:needs-owner`, in the words of `Get-SfRoomNotKnownText`.
   - This differs from the list in What it must prove for the first two.
2. **The Not known reasons gave no step.** Fixed: each names the step for its
   cause. When two facts are Not known, the reason names both, so that the
   owner corrects them in one step. A fact that is Not known now comes before
   "off" and "not accepted". "To start the job, set it on" was not true there.
3. **The user guide did not say that a label for a cloud or runner builder
   needs an item file that the factory can read.** Fixed.
4. **The architecture page did not name the gap that is left.** Fixed: it names
   SF-ROUTE-PIN-PLACES-1.
5. **Routing's own reasons do not name the label either.** It was there before
   this item. Not built here: SF-ROUTE-OWNER-STEP-1.

Tests: the way out of 14 cases from GitHub's answers in
`Coordinator.Tests.ps1`. Each case runs four times, then does what the reason
says, and one builder starts. For a wait for the owner, a run before the label
is removed starts nothing. `WorkTypeLabel.Tests.ps1` (43) and
`StepTable.Tests.ps1` (2 more) hold the reasons, their length and the two
waits. The new tests failed on the code before this round.

Mutation checks of this round: 29 applied, 29 caught. They cover the step and
the label words of each cause, which wait each cause gives, the order of the
causes, and the reader of the answer in the step table.
