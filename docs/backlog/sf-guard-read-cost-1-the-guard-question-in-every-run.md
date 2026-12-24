# SF-GUARD-READ-COST-1: the coordinator asks the guard in every run for each job at CI, even when nothing changed

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-GUARD-1 (review). Kind: code and probe.

> **Open board** | Stage 1: pieces | 78 | **SF-GUARD-READ-COST-1** | **Each run reads the whole merge proof again for every job at CI that waits, and the time of those reads is not measured** |

## What it is

Design section 5, How the coordinator asks the guard. For each job at CI
with a passed `CI result` and a SHIP, every coordinator run that reads the
job builds the merge proof again and asks the guard: before the claim, and
again after a claim when the run writes. The merge proof is 18 GitHub reads
with one workflow file, and 2 more for each workflow file more
(`MergeProof.Tests.ps1` counts them). A job that waits for the merge
command, or waits on a plain refusal, takes those reads in each hourly run
and each event that reaches it.

Nothing in the status comment proves that the proof is the same as before.
The pause, the release stop, the CI result on main, the records on the job
ticket, the settings and the workflow files on main can each change with no
new commit. So the coordinator cannot skip the question on what it stores
today, and a refusal it skipped could keep a job waiting after its cause is
gone.

What is not known:

- The time of one GitHub read from a cloud scheduled task (each read starts
  `gh`). So it is not known that the hourly run's 10 jobs
  (`SweepStride`) fit its 420 second limit when many jobs wait at CI.
- How many reads the GitHub rate limit leaves for the rest of the factory
  when many jobs wait at CI.

Ways to close it, to choose by measurement:

- Measure the time of the merge proof reads in a cloud scheduled task in
  `factory-sandbox`, and set a count of guard questions for one run.
- Store in the status comment what a decision was made on (the head commit,
  main's head commit, the time of the newest control issue event, the
  newest record comment), and ask again only when one of them changed or an
  hour passed. That needs a job-status schema change.

## What it must prove

- A measurement in `factory-sandbox`: the time of one guard question from a
  cloud scheduled task, and the time of an hourly run with 10 jobs at CI.
- A Pester test of the rule chosen: a run asks the guard only when the rule
  says, and a change to each input the rule names makes it ask again.
- A mutation for each rule.

## Added 2026-12-11 (SF-CI-RESULT-READ-1)

The `CI result` read is now one read of jobs for each workflow run of the
head and of main, where it was one read of check runs for each commit. With
one workflow file and three workflow runs, one merge proof is 19 GitHub
reads, not 18 (`tests/unit/MergeProof.Tests.ps1`). Since 2026-12-24 it is
20: the issue events of the job ticket are one read more
(SF-OWNER-LABEL-RULE-1). Each more workflow run on
the head or on main adds one read.

The count has no fixed limit. The bootstrap's coordinator workflow runs on
`issues`, `issue_comment` and `schedule`. If GitHub gives those runs main's
head as `head_sha` (not verified), each such event adds a run on main's
head and one more read to each merge proof. Each more read is one more
chance of a failed read, and a failed read makes the job wait. A way to
look at: read the jobs only of the runs whose `path` is the CI workflow
(found by the review of SF-CI-RESULT-READ-1).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 14 (later): no cache, and the same reads again in each run; two writers of the status comment; CI does not run the guard's mutation list; `Get-SfNextStep` has 587 lines.
