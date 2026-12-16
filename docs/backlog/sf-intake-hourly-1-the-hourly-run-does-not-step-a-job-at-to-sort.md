# SF-INTAKE-HOURLY-1: the hourly run does not step a job at To sort, so a missed event leaves its job facts unwritten

**DONE 2026-12-16.** PR: fix/sf-intake-hourly-1-to-sort-steps. Filed 2026-12-14 by SF-ROUTE-INPUTS-1. Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-INTAKE-HOURLY-1** | 2026-12-16. **The run with no issue steps a job at To sort, so the job ticket that intake makes gets its job facts in the same run** |

## What is wrong

SF-ROUTE-INPUTS-1 made the step table write the job fact labels at To sort
(design section 4, The intake step). The hourly run picks its jobs with
`Select-SfJobsToStep`, and that function still leaves a job at To sort
alone. Design section 5 says the same: the hourly run steps the job tickets
at Ready, Building, Review and CI.

So the intake step runs only on an event on the job ticket, for example the
label event of `factory:to-sort`. If GitHub drops that event (the hourly cap
of design section 5), the job stays at To sort with no job facts, and no
run makes it wait for the owner.

SF-ROUTE-INPUTS-1 did not change this: design section 5 was owned by
another open branch (SF-WORKER-ADMIN-TOKEN-1) at that time.

## What it must prove

- Design section 5 first: the hourly run also steps a job at To sort that
  does not wait for the owner.
- A test of `Select-SfJobsToStep`: a job at To sort is picked; one that
  waits for the owner is not.
- A coordinator test: the hourly run (no issue) writes the job facts of a
  job at To sort, and a second hourly run writes nothing and posts no claim.
- A mutation of the new rule, caught.

## Added 2026-12-16 (SF-INTAKE-1)

Intake now makes the job ticket in the run with no issue. On the GitHub
Actions host it writes with `GITHUB_TOKEN`, and a write with that token
starts no workflow run (design section 14.5). So the new job ticket gets no
event, and no run steps it at To sort until this item is done. The first
end-to-end run (SF-FIRST-RUN-LIST-1) needs it. Intake runs before the run with
no issue reads the open issues, so once that run steps a job at To sort,
the run that made the job ticket can step it, if GitHub lists the new issue
at once (SF-INTAKE-SANDBOX-1).

## Added 2026-12-16 (review of SF-INTAKE-1)

The first run needs this item, so it is rank 5 of the ranked list in
SF-FIRST-RUN-LIST-1, and its board order is 5. The trace:

1. On the GitHub Actions host, intake runs in a run with no issue: a run
   for a finished CI run (`workflow_run`), a dispatch, or the hourly run.
2. It makes the job ticket with `GITHUB_TOKEN`, so the new job ticket gets
   no event and no run of its own (design section 14.5, probe 3).
3. The same run then steps the job tickets that `Select-SfJobsToStep`
   picks, and that function leaves a job at To sort alone. So do the later
   runs with no issue.
4. The decider is asked at To sort (SF-DECIDER-FIRE-1), and the job moves
   to Ready from To sort (SF-INTAKE-READY-1). With no step at To sort,
   neither happens, and the job stays at To sort with nothing that says
   why.

The owner's own label writes do start runs, so the owner can still sort a
job by hand. The first run is meant to show the decider sort it.

## Done (2026-12-16)

What changed:

- `docs/design.md` first. Section 5 (the run with no issue) says the run
  steps each open job ticket at To sort, Ready, Building, Review or CI, and
  never a job that waits for the owner. Section 4 (How intake makes a job
  ticket, The intake step) says the run that makes a job ticket steps it.
- `Select-SfJobsToStep` picks a job at To sort that does not wait for the
  owner. The help of `Invoke-SfCoordinatorRun` and a comment at the intake
  call say why intake comes before the read of the open issues.
- `docs/architecture.md` (Which jobs, the gaps table, the test count),
  `docs/user-guide.md` (Open a job ticket) and the rank 5 line of
  SF-FIRST-RUN-LIST-1 say the same.

The decision on the run that does intake: it steps the new job ticket in
the same run. Intake runs first, and the run then reads the open issues
fresh, so the new job ticket is in the list when GitHub lists it. The run
steps one job at a time, each under its own lock (the concurrency group on
the GitHub Actions host). If GitHub does not list the new issue yet, the
next run with no issue steps it. No code changed for this: the order was
already intake, then the read. A test and mutation M3 hold it now.

The limits and the sweep order stay as they were. A job at To sort is one
more job in the list of the sweep, so it counts in the bound of section 5
and in the 7 minute time limit. A job at To sort that only waits gets a
read and no claim (`Get-SfCoordinatorClaimNeed`).

What the later items inherit. SF-DECIDER-FIRE-1 (the question to the
decider) and SF-INTAKE-READY-1 (the move to Ready) change only the To sort
branch of `Get-SfNextStep`. Every run with no issue reaches that branch now,
also on the GitHub Actions host, so neither item needs to change the pick.
A job at To sort that waits for the owner is still never picked: a step
that the owner must answer needs an event from the owner.

Tests (`tests/unit/Coordinator.Tests.ps1`, 335 to 343 test blocks):

- The pick: To sort is picked, with or without job facts; To sort that
  waits for the owner, and the lock issue, are not. The old pick test and
  the old hourly run test were changed on purpose, with a comment.
- The run with no issue writes the job facts of a job at To sort; a second
  run with no issue writes nothing and posts no claim.
- A job at To sort that waits for the owner: the run with no issue reads it
  not and writes nothing.
- While the decider runs, the run with no issue writes nothing.
- The life of the run with no issue ends in the end state of a run for the
  job; a stop before each of writes 1 to 4, then later runs, ends in the
  clean end state with each fact label once (hard rule 3).
- With the lock none and with the comment lock: intake makes the job ticket,
  and the same run writes its status at To sort; a second run makes no
  second job ticket and writes nothing. A stop before each of writes 1 to 4
  with the lock none, then runs with no issue, ends with one job ticket in
  the clean end state, with one named exception (below).

The model of GitHub in that file now lists the folder `docs/backlog` and
takes a POST of a new issue, so a coordinator test can run intake and the
step together.

Mutation checks (3 applied, 3 caught; each run on `Coordinator.Tests.ps1`,
the file restored in a `finally`):

- M1: To sort removed from the states of the pick. Caught: 13 failed.
- M2: the skip of a job that waits for the owner removed. Caught: 7 failed.
- M3: the read of the open issues moved before intake. Caught: 7 failed,
  among them both tests of the run that makes and steps a job ticket.

Found on the way, filed:

- SF-OWNER-FLAG-NO-RUN-1: on the GitHub Actions host, a run that stops
  between the owner flag and the status comment leaves no reason. The run
  with no issue never picks a job that waits for the owner, and the
  coordinator's own label write starts no run. The kill-resume test holds
  this as a named exception at write 3.