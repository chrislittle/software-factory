# SF-STEP-INPUT-1: the boundary builds the step table's input from GitHub and keeps the one status comment

**DONE 2026-11-29.** PR: feat/sf-step-input-1. Filed 2026-11-28 by SF-STEP-TABLE-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-STEP-INPUT-1** | 2026-11-29. **The coordinator reads the workers, the review verdicts, the pull request, the CI result and main merged in, so a job moves from Building to Review to CI by itself** |

## What it is

SF-STEP-TABLE-1 built `Get-SfNextStep`, a pure function that takes the job's
state as one document (its help block lists every key). SF-COORDINATOR-1
builds the entry point that runs it under the lock. This item builds the
boundary reads and writes the entry point needs, in
`src/SoftwareFactory/Private/external/` (CLAUDE.md hard rule 2):

- The ONE status comment is the factory's own, found by its author and its
  marker. A comment by anyone else that holds the marker is not the status
  comment. The boundary edits it in place, and makes it only when the job has
  none. It writes the body that `ConvertTo-SfStatusComment` gives.
- Every `CI result` run on the branch, every comment and every label is read
  to its last page, or the read is a `failedReads` entry (design section
  14.1, SF-READ-WAIT-1).
- The review verdicts carry their commit, their source and `trusted`
  (SF-VERDICT-SOURCE-1 decides how `trusted` is proven).
- The workers come from each work type's status script, keyed by kind, round
  and start commit. `builderRoom` comes from the registry (SF-REGISTRY-1).
- The step table's `mergeCall` is `allowed` only when the part that runs it is
  the one the settings file names in its `mergeCall` field (SF-SETTINGS-1:
  `coordinator-routine`, `azure-functions` or `owner-command`). It is
  `not-allowed` for any other part, and also for `not-decided`. It is
  `not-known` when the settings file cannot be read.
- A verdict's `trusted` starts from the settings file's `trustedSources`, and
  SF-VERDICT-SOURCE-1 decides what more it needs.
- "Main merged in" is read for the pull request head, or it is `$null`.
- If the head branch was deleted while its pull request is open or merged,
  `branch.head` comes from the pull request's head commit. A merged job
  whose branch was deleted after the merge must not read as "no commit".

**One job reader (from the architecture review, 2026-11-29,
SF-ARCH-REVIEW-1, finding Q2.3).** Today three parts read a job in three
ways: `Read-SfCoordinatorJob` (on the coordinator branch),
`Read-SfMergeProofAnswer`, and `tools/Export-SfAppSnapshot.ps1` with its own
`gh` call. This item builds one reader, `Read-SfJob`, in the boundary, with
one schema, and the three parts use it. GitHub stays the one store: no
second store and no cache. The merge proof stays fresh for each merge. Later,
conditional requests can save reads (the review read that a 304 answer does
not count against the primary rate limit).

## What it must prove

- The coordinator, the merge proof writer and the app snapshot read a job
  through `Read-SfJob` only: a Pester test finds no other job read in
  `src/` and `tools/`.
- A worker the run started shows in the next read of the same run, so the
  step table does not start it again before the run ends.
- A deleted head branch with a pull request gives `branch.head` from the
  pull request.

- Pester tests with the boundary's GitHub calls mocked: the document has
  every key the step table needs, from real-shaped GitHub answers.
- A status comment by another account that holds the marker is not read as
  the status comment.
- A paged list is read to its last page, or the read is a `failedReads`
  entry (design section 14.1).
- A read that fails gives a `failedReads` entry, never an empty list.
- A sandbox run in `factory-sandbox` reads one real job into the document.

## Done (2026-11-29)

**What changed.** `docs/design.md` first: section 4 gets the end record
(`end worker <kind> round <n> commit <commit or none> result <finished or failed>`,
whose exact line the start record gives the worker); section 5 gets "How the
coordinator reads a job"; section 14.1 names the new failed reads. The
coordinator's reader (`Read-SfCoordinatorJob`, pure parts in
`CoordinatorJob.ps1`) now reads:

- the workers: a start record from a coordinator source, ended by an end
  record of the same kind, round and commit. A builder's end record counts
  from an account in `owners`; a reviewer's or security reviewer's from a
  trusted source of that kind. A reviewer also ends at its verdict record on
  its start commit (without that, a fix verdict left a "running" reviewer and
  no builder could start: found by a test). An edited end record is Not known;
- the verdicts through `Get-SfJobRecord`, split out of
  `Get-SfMergeProofRecord`: one parser, the same trusted sources and edit
  rule. `SHIP` is ship, `CLEAN` is pass, `FIX FIRST` is fix; any other word
  is never a pass;
- at Review, CI and an unrecorded Merged: the branch's pull requests
  (`head=<owner>:<branch>`, `state=all`, every page). One open counts, two
  open are Not known, then the newest merged, then the newest closed. A
  deleted branch takes the head of an open or merged pull request;
- with a head: the `CI result` check runs made by GitHub Actions, through the
  merge proof's paged read with the `total_count` check;
- at CI with an open pull request: main merged in, by the guard's rule.

Every GitHub failure is a `failedReads` entry (the read-wait count of
SF-READ-WAIT-1); a document it cannot read, or a part it was not given, is a
`readErrors` entry. The bootstrap's builder template says to post the end
record. The status script of a work type is not used: a cloud coordinator
cannot run a PC script (design section 5 says why).

**Tests.** `tests/unit/JobReader.Tests.ps1` (90 tests, new): the end record,
the workers, the verdicts and the shared reader, the pull request choice
(with `merged_at` as a DateTime), the CI runs, main merged in, the read
need, and the step table's input. `tests/unit/Coordinator.Tests.ps1`: the
model of GitHub gets pull requests, check runs, branches, the compare and
`updated_at`; new tests drive Building -> Review -> CI, the failed reads,
a list cut short, a deleted branch and a recorded merge; a kill-resume life
from Ready to the guard is stopped before each of its 19 writes (comment
lock) and 13 writes (no lock). Eight older tests that expected "the state of
the workers is not read" were rewritten to the new rule, each with a comment.

**Mutation checks.** 62 applied, 62 caught (M01 to M63, M12 and M22 not
run: M12 is equivalent for every reachable order, M22 only makes the record
reader throw). Each ran with a time limit (240 s, or 600 s for the
coordinator file); the model of GitHub keeps its call limit of 1000.

**Sandbox, `factory-sandbox-new`, 2026-11-29.** A builder run by hand pushed
`factory/job-6` (commit 685b7fb, the item file SB-PROBE-1) and posted the
end record with `gh`. Measured: that comment has the owner's login and
`performed_via_github_app` null. This branch's reader, run read-only from a
PC against issue 6, gave a finished builder, the branch head, no pull
request, no CI run, the pause false, no read error and no failed read. The
step table answers "start the reviewer at 685b7fb, labels +review -building"
once the owner removes `factory:needs-owner`. The pull request list, the
compare (main merged in: true) and the CI result check runs on main were
read from the same repository; `merged_at` arrived as a DateTime. Not done
live: the sandbox runs the module copy at factory commit 1b71b10, which
cannot read an end record, so the coordinator there still makes the job wait
for the owner. The move to Review waits for this branch to merge and a
bootstrap pull request that refreshes `.factory/module`. Review stops there:
the sandbox's settings name no reviewer source, so no SHIP can count.

**Left out, each its own item.** SF-JOB-READER-1 (the merge proof and the
app snapshot still read a job with their own reads: the first What it must
prove bullet above); SF-BUILDER-SOURCE-1 (no builder trusted source);
SF-OWNER-WAIT-REASON-1 (a stop at the guard step loses the guard's reason:
found by the kill-resume test, held there as a named exception);
SF-REVIEWER-END-RECORD-1 (the reviewer templates do not name the end record).

**Independent review (7448510): SHIP with notes. Each note and what was done.**

1. Review moved to CI for any pull request the reader chose, so a merged or
   closed one gave the false reason "The pull request is open." Fixed in
   `Get-SfNextStep`: only an open pull request moves the job to CI. A merged
   one and a closed one keep the job at Review and wait for the owner with
   the true state; any other state is Not known. Design section 5 says so.
   StepTable tests for open, merged, closed, an unknown state and none.
2. The README and design section 5 said a job at Review with no pull request
   waits for the owner. The step writes its labels first, so it really waits
   at CI. The words now say that, and the coordinator test checks the labels
   (`factory:ci`, `factory:needs-owner`) and the status state.
3. A context with no trusted sources or no owners read as "nobody is
   trusted". Now `Read-SfCoordinatorJob` passes `$null`, and
   `ConvertTo-SfCoordinatorJob` makes it a `readErrors` entry: the job waits
   for the owner and no worker starts. An empty list of owners stays a known
   answer. Tests in JobReader and Coordinator.
4. Filed SF-FOOTER-EDIT-PROBE-1: whether the footer Claude Code adds counts
   as an edit, which would make every record from a cloud scheduled task
   read as Not known under the merge proof's edit rule.

Mutation checks of the fixes: 7 applied, 7 caught (R01 to R07). A first
form of R06 (`else { @() }`) was equivalent: PowerShell gives `$null` for
an empty array from an `if`; the form `else { , @() }` was caught.
