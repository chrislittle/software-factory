# SF-INTAKE-HOURLY-1: the hourly run does not step a job at To sort, so a missed event leaves its job facts unwritten

**OPEN.** Filed 2026-12-14 by SF-ROUTE-INPUTS-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 5 | **SF-INTAKE-HOURLY-1** | **A job at To sort gets its job facts only on an event: the run with no issue does not step it** |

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