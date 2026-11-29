# SF-MERGE-COMMAND-1: the owner can merge a job from a PC, and the command runs the guard and merges at the commit it allowed

**DONE 2026-11-29.** PR: fix/sf-merge-command-1-sandbox-proof.

> **Open board** | Closed since this list was last checked | 1 | **SF-MERGE-COMMAND-1** | 2026-11-29. **The owner's merge command merged a sandbox job at the commit the guard allowed, and refused a job after a later push** |

## What it is

Design section 5, "Who makes the merge call", way 3. A routine's auto mode
safety check refused the merge call, so one way is that the owner merges.
GitHub's merge button names no commit, so it cannot carry the guard's commit
id. A tool, `tools/Merge-SfJob.ps1 -Repository <owner>/<name> -Job <issue>`,
reads the job fresh from GitHub, runs the guard (SF-GUARD-1) on the pull
request's head, and only on an allow makes the merge call with that commit id
through the boundary folder. On a refusal it prints each reason and merges
nothing.

## What it must prove

- Pester tests with the boundary mocked: an allow merges with exactly the
  commit id the guard allowed; each refusal merges nothing and prints the
  reason; a head that moved after the check gets GitHub's refusal and the tool
  says so.
- In `factory-sandbox`: one job merged with the tool, and one refused because
  a commit was pushed after the check.
- No interactive prompt (CLAUDE.md hard rule 6): the owner's run of the tool
  is the decision.

## Built so far (2026-11-29)

Branch `feat/sf-merge-command-1`. Everything but the sandbox merge is built.
This item stays OPEN until the sandbox proof is done (What is left, below).

**What was built.**

- `tools/Merge-SfJob.ps1 -Repository <owner>/<name> -Job <issue> -PullRequest <number>`
  calls `Invoke-SfJobMerge`. The tool takes the pull request number too:
  nothing on main yet finds a job's pull request (the branch name rule is on
  branch `feat/sf-coordinator-1`). The merge proof binds the two: the review
  record must be on the job ticket for the pull request's head commit, and
  the pull request must change the item file the job ticket names.
- `Invoke-SfJobMerge` (Public) reads the answers with
  `Read-SfMergeProofAnswer`, builds the proof with `New-SfMergeProof`, asks
  `Test-SfMergeAllowed`, and does what `Get-SfMergeCommandPlan` says.
- `Get-SfMergeCommandPlan` (Private/mergecommand, pure) decides: merge,
  finish, nothing to do, refused or Not known. It merges only on the guard's
  allow for the pull request's head and number, with the job ticket at CI,
  and with `mergeCall` `owner-command` or `not-decided` in main's settings.
  `coordinator-routine` and `azure-functions` are refused: two parts would
  merge one job. No schema change was needed: `owner-command` was already in
  the target-settings schema.
- `Invoke-SfGitHubMergeCall` (Private/external/MergeCommandGitHub.ps1) is the
  factory's one PUT. It reaches one path, with the commit id required as a
  lower-case 40-character id. HTTP 405 and 409 are refused; any other answer
  is Not known, because the merge can have happened.
- After the merge call: `factory:merged` is added, then `factory:ci` is
  removed, then the coordinator's status comment is edited. The status
  document is built before the merge call; if it cannot be built, nothing
  merges. A job ticket with no coordinator status comment gets none: the app
  reads only the coordinator's, and the step table's record-merge step writes
  it on the coordinator's next run.
- A run that finds the pull request merged makes no merge call. It finishes
  the labels and the status comment only when the head commit has a trusted
  SHIP review and a passed `CI result` (the step table's rule).
- `docs/design.md` section 5 has a new part, "The merge command".
- The recorded merge proof answers and their helpers moved from
  `tests/unit/MergeProof.Tests.ps1` to `tests/unit/_MergeProofAnswers.ps1`,
  unchanged, so both test files start from the same real answers.

**Tests.** `tests/unit/MergeCommand.Tests.ps1`, 69 tests (71 after the review). The reader, the
proof writer and the guard run for real on the recorded sandbox answers; only
the boundary is mocked. They cover: an allow merges once at exactly the head
commit, then Merged, then the status comment; each refusal (four guard
refusals with each reason printed, not at CI, closed, another merge part) and
each Not known (settings, labels, pull request, comments, two state labels,
two status comments, a status comment for another issue, no review link, no
CI link, a decision for another commit or pull request, a decision or a
mergeCall outside the fixed set) writes nothing; HTTP 409 says a commit came
after the check and writes no label; HTTP 405 and an unconfirmed call write no
label; kill-resume at each of the four writes ends in one state with one merge
call, and a third run changes nothing; the boundary sends PUT with `sha` only,
refuses a short or upper-case id, and maps each status; PUT appears in `src/`
only in `Invoke-SfGitHubMergeCall`, and `Invoke-SfGitHubRest` refuses PUT.
The tests failed before the code (52 failed with the three source files moved
aside).

**Mutation checks: 36 applied, 36 caught.** M1 the merge call carries main's
head; M2 a guard refusal is ignored; M2b any decision is allow; M3 and M3b no
check that the allow is for this head and pull request; M4 and M4b no CI
state check, a label problem ignored; M5 a closed pull request; M6 and M6b
another merge part, an unknown mergeCall; M7 a merged pull request not seen;
M8 and M8b a merged pull request with a failed CI result or no review; M9 any
state labels moved; M10 and M10b a refused call goes on, a 409 not said; M11 a
throw counts as merged; M12 to M12e the boundary's status map, merged false,
no sha, any-case id; M13 a label already gone throws; M14 and M15 two status
comments, another issue's; M16 a merged status written again; M17 any
account's marker comment; M18 any account's review link; M19 the first CI
run, not the pull_request run; M20 security never needed; M21 the needs-owner
flag dropped; M22 the general call takes PUT; M23 the round from the old
status; M24 the labels before the merge call; M25 a status that cannot be
built does not stop the merge; M26 the merged path skips the label removal.
M2b and M6b survived at first; two plan tests were added, and both were then
caught.

**Sandbox, `factory-sandbox`, 2026-11-29.** Probe job ticket #32 (at CI,
round 1) and pull request #33 (branch `probe/merge-command-1`, `CI result`
passed). The tool read everything and the guard refused: "Review: no review
verdict is on record." and "Version: Not known. The guard could not read the
item version or the version in work." It printed both, merged nothing, and
exited 1. The pull request is still open.

**What was left after the first round: the sandbox merge** (done below). An allow in the sandbox needs a review
record on the head commit from a trusted reviewer source: in
`factory-sandbox` that is a routine (the owner's login with GitHub App
`claude`). A comment from a PC has no GitHub App, so it does not count, on
purpose. The job ticket must also name an item file on main that the pull
request changes. Then:

1. Run the tool on that job: it merges, and the job ticket is at Merged.
2. On a second probe job with an allow, push a commit after the guard's check
   and before the merge call: GitHub answers HTTP 409, and the tool says so.

**Independent review, round 1 (commit ed8cb77): FIX FIRST, four findings.
Each was fixed in this branch.**

1. The boundary's comment said nothing through the general call can merge,
   with no source. A POST can merge: GitHub's "Merge a branch",
   POST /repos/{owner}/{repo}/merges
   (docs.github.com/en/rest/branches/branches#merge-a-branch, read
   2026-11-29). The comment now says the general call has no PUT, and cites
   that page. A new test fails on any merges path in the code of `src/`,
   the app's boundary folder too. `GitHubRest.ps1` is not changed: branch
   `feat/sf-coordinator-1` changes it.
2. The PUT gate matched upper-case PUT only. It now reads PUT as a method in
   any case: a string that is the word alone, or the value of `-X`,
   `--method`, `-Method` or a fetch method. Planted forms prove it, and the
   word in a sentence (the bootstrap's pull request title) is left alone.
3. A mutation survived: a status comment that says Merged at another commit
   counted as already written. A new test writes it again with the merged
   head, and a run after that has nothing to do.
4. The board line now says what is left: the sandbox merge.

**Review-round mutation checks: 5 applied, 5 caught.** N1 a POST to the
merges path in the module; N1b the same in the app's boundary; N2 `-X put`
elsewhere in `src/`; N2b `--method Put` elsewhere in `src/`; N3 the commit
check dropped from the already-merged test. The test file now has 71 tests.

Found on the way, each filed: SF-MERGE-COMMAND-LOCK-1 (the coordinator's
lock), SF-MERGE-COMMAND-WRITERS-1 (one label and status writer),
SF-MERGE-COMMAND-EDIT-PROBE-1 (an edit from a PC keeps the routine as the
comment's GitHub App: not measured).

## Done (2026-11-29)

The sandbox proof ran in `factory-sandbox` on 2026-11-29, with branch
`fix/sf-merge-command-1-sandbox-proof` (main after pull request 25, plus the
fix below). The trusted review records came from a review probe routine,
made and run by the coordinating session; it posts as the owner's login with
GitHub App `claude`, the reviewer source the sandbox's settings trust. The
routine stays disabled. No sandbox setting and no safety setting changed.

**A defect found by the sandbox, fixed with a test.** The first run on job a
gave "Version: Not known". The cause: when a pull request changes exactly one
file, `New-SfMergeProof` passed that one file to the version reader through a
`$( )` subexpression, which unrolled the list of one to the file itself. The
reader then read "the pull request does not change the item file". Every
pull request that changes one file got a Not known version, and the guard
refused it. The fix keeps the list as a list
(`src/SoftwareFactory/Private/mergeproof/New-SfMergeProof.ps1`). A new test
in `tests/unit/MergeProof.Tests.ps1` (a pull request that changes only the
item file gives the version, and the guard allows) failed before the fix and
passes after. Mutation P1, the old subexpression put back: caught (1 failed).
No other place in `src/` passes a list through `$( )`. Two places pass one
string that way (BootstrapPlan.ps1 and Invoke-SfJobMerge.ps1); a string
cannot be unrolled, so neither is a defect.

**Job a: merged at the guard's commit.** Job ticket 35 (SB-LOCALE-1, at CI,
round 1), pull request 34 (one added note line in the item file the job
ticket names), `CI result` passed, the routine's SHIP record on d8a3582 and
the routine's status comment (State: CI).

- The tool printed: "The guard allowed the merge at commit d8a3582.",
  "GitHub merged pull request #34 at commit d8a3582.", "The job ticket is at
  Merged.", "The status comment says Merged." It exited 0.
- GitHub: pull request 34 merged, head d8a35824. Merge commit ae825699, with
  parents f3e245b (main before) and d8a3582 (the allowed head). Main is
  ae825699.
- Labels after: `factory:merged`, `round:1`, `probe:review-me`;
  `factory:ci` is gone.
- The status comment now reads "State: Merged. Round 1 of 3.", with the merge
  record: commit d8a3582, the link to the SHIP record, the link to the CI run.
- A second run printed "Pull request #34 is merged at commit d8a3582. The
  merge command makes no merge call." and "The job is at Merged. Nothing
  changed." It exited 0.
- The edit from the PC kept the comment's author: `user.login` the owner,
  `performed_via_github_app` `claude` (created 13:25:48Z, edited 13:26:56Z).
  That closes SF-MERGE-COMMAND-EDIT-PROBE-1.

**Job b: a push after the check, refused, nothing merged.** Job ticket 37
(SB-PS72-FLOOR-1), pull request 36, main merged into its branch, two added
lines in its item file, `CI result` passed, the routine's SHIP record on
e0734c6.

- Read only, before the push: the merge proof and `Test-SfMergeAllowed` gave
  `allow` for head e0734c6, pull request 36, with no reason.
- Then one more commit was pushed (head 26c76ab), and the tool ran. It
  printed "The guard refused the merge.", "CI result: no run of the CI
  workflow by GitHub Actions is on commit 26c76ab.", "Review: the SHIP verdict
  is for commit e0734c6, not for the head commit 26c76ab.", "Nothing
  changed." It exited 1.
- GitHub: pull request 36 open, not merged; labels unchanged (`factory:ci`,
  `round:1`, `probe:review-me`); main still ae825699.
- So the refusal came from the guard, which runs again at the moment of the
  merge call. GitHub's HTTP 409 for a push between the guard's check and the
  merge call was not reached: the tool checks and merges in one run, a few
  seconds apart. It is measured for a bare merge call (SF-ROUTINE-PROBES-1)
  and tested with the boundary mocked; SF-MERGE-COMMAND-409-1 measures it
  through the tool.

**Probe objects left in `factory-sandbox`:** job tickets 32, 35 and 37, pull
requests 33 and 36 (open, not to merge), the label `probe:review-me`, and
the disabled review probe routine.

**Mutation checks, all rounds: 42 applied, 42 caught** (36 in the build, 5
in the review round, P1 here).

New item filed: SF-MERGE-COMMAND-409-1.