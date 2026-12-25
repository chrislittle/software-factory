# SF-CI-RESULT-STEP-1: the guard does not yet check that the CI result job fails when a job it needs fails

**DONE 2026-12-24.** PR: fix/sf-ci-result-step-1-changed-step-is-seen. Filed 2026-11-29 by SF-MERGE-PROOF-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-RESULT-STEP-1** | 2026-12-24. **The guard refuses a merge when the CI result job, or the workflow around it, is not the factory's own** |

## What it is

SF-MERGE-PROOF-1 and SF-CI-RESULT-NEEDS-1 made the guard read the `CI
result` job of the CI workflow at the head commit: it must need every other
job and run with `if: always()`. The guard does not read what the job's
steps do. A branch can change the step to `exit 0`, and `CI result` then
passes while a job it needs fails.

Today one thing stops it: the target's settings file can list `.github/**`
as a security pass path, and the security reviewer then reads the change.
That depends on the target's settings. Options to weigh:

- the merge proof gives whether the CI workflow file at the head is the same
  as on main, and the guard needs the security pass when it is not;
- the guard compares the `CI result` step with the bootstrap's script
  (`Templates/bootstrap/ci-result-step.txt`).

Change `docs/design.md` first.

## What it must prove

- A Pester test: a proof whose `CI result` job at the head has a step that
  does not fail on a failed job is refused, or needs the security pass,
  whatever the settings' risky paths say.
- A mutation for the new refusal (CLAUDE.md hard rule 12).
- In `factory-sandbox`: a pull request that changes the `CI result` step to
  pass always is refused by the guard.

## Done (2026-12-24)

**What changed.** The guard compares the `CI result` job at the head commit
with the factory's own job (design section 5, Merging). It refuses when the
check step, a key of the job or a key of the workflow is not on the list. The
other option, the security pass, adds nothing: the floor of risky paths holds
`.github/**` already (SF-RISKY-FLOOR-1), and that pass is a model's judgement.

- `Private/bootstrap/CiResultJob.ps1` is the one rule. The merge proof, the
  bootstrap and the readiness check read through it.
- The name, the `needs` and the `if` of the job come from the tree of the
  file. This closes SF-CI-RESULT-READ-TREE-1.
- The merge proof has version 8: `ciResultJob.differences` and
  `ciWorkflowsNotRead`, and `found` can be null. Version 7 is that of
  SF-OWNER-LABEL-RULE-1, which this branch has merged in.
- The bootstrap and `Test-SfFactoryReady` name each difference and what the
  owner does. The agent guide has the whole job (The CI result job).

**What it costs.** A target with its own `CI result` script, or with `env` at
the top of its CI workflow, gets no merge until the owner changes it. The
owner can reverse the choice on `env`.

**Tests.** `tests/unit/CiResultJob.Tests.ps1` is new. It drives each workflow
text through the proof, the schema and the whole guard. On the code before
this item, 139 of its 166 first tests failed, most because the guard allowed
the attack. Cases were added to the tests of the guard, the attack list, the
bootstrap and the readiness check. The check script was also run by hand with
needed jobs named `Keys`, `Count`, and `Tests` beside `tests`: it failed each
time that one of them failed.

**Mutation checks.** 67 applied, 67 caught, one at a time, in copies of the branch (before review round 1).
Four survived the first runs. Three showed a missing test: text of the same
length with a hidden character at another place, a second variable after the
good one, and a second `jobs` key with the same job ids. One showed a
condition in the bootstrap that nothing needed, and it is removed.

**Review round 1 (commit `54577b32`: FIX FIRST).** Each finding was checked in
the code and seen to fail in a test before the fix.

1. A job id used two times hid one of the jobs, and the guard allowed the
   merge. The reader now refuses a key that is there two times in every
   mapping: the workflow, `jobs`, a job, a step, `env`, and a mapping in
   brackets. In the first four, two keys that differ only in case count too.
2. A plain value over an empty line was read with a space. YAML gives a line
   break, and the reader now does too. A text in quotes over more than one
   line is still refused, and a block text keeps its empty lines.
3. The stop for a working directory gave the job by hand as a way out, and the
   guard refuses that job. It now says to move the working directory. The stop
   for a job with its own `if:` had the same fault, so it is corrected too.
   Every other advice to add the job names the section of the agent guide.
4. An unrelated workflow file that the factory cannot read stopped each merge,
   and nothing named it. The proof has the new field `ciWorkflowsNotRead`. The
   guard, each state of the bootstrap and the readiness check name the file.
   The agent guide lists the forms that the factory reads. An ordinary job
   name as a block text is read.

Notes: the guard's reason names a block-text name as a cause. The readiness
check says Not known when a file that it cannot read could hold the job. The
review-traps skill has the three new kinds.

Mutation checks of the round: 30 applied, 30 caught. Two survived the first run,
and each showed a weak test: the advice to add the job after an unread file,
and a file on main with no text.

**Review round 2 (commit `f2f4cb2c`: one thing to fix, in the words).** Each
finding was checked in the code and seen to fail in a test before the fix.

1. The agent guide's list of forms left out ordinary ones. It now has a line
   for each reason that the factory can give. One test holds the list and the
   reader together. It reads each reason from the code, and each one must have
   a case. Each case names its line of the guide, a form that the reader
   refuses, and the same thing in a form that it reads.
2. A job name with an escape in quotes (`"Publish \"docs\""`) is now read. The
   reader only checked the escapes before, so it now decodes them. Only a job
   name uses that text: each other check still refuses an escape. A name that
   an escape makes into `CI result` is Not known.
3. An empty `name:` stays Not known, and the guide names it. GitHub's
   documentation does not say what GitHub shows for it.
4. "Names the line" is now "the line or the job" in the guide, in the guard's
   reason and in the design.
5. The guard's reason names three files at most. It counts the others, and
   each name in another form or longer than 100 characters.
6. The merge proof reads each workflow file on main one time.
7. The bootstrap gives the reason for a file that it cannot read one time.

Found on the way: the guide said that a tab is allowed in each block text. A
tab before the first letter of a line is not. A comment after `jobs:` made the
file Not known, and a comment after `on:` hid the `pull_request` trigger from
the bootstrap. Both are now read.

Mutation checks of the round: 37 applied, 37 caught. The full suite did not
run on this commit: it runs after the next change.

**Review of round 2 (commit `a312f1d2`: SHIP, 0 to fix).** Two small things
were done after it.

1. The test of point 1 did not see the reason in the reader's `catch` block,
   for an error that nobody foresaw. It now reads the reasons there too, and
   the guide has a line for that one. No text is known that gives it, so its
   case stops the reader with a mock.
2. Older defects in how the bootstrap reads a trigger are filed as
   SF-BOOTSTRAP-TRIGGER-READ-1. None can open the guard.

Mutation checks: 3 applied, 3 caught.

**Meeting point with SF-OWNER-LABEL-RULE-1** (merged in at commit
`2d7c76e4`). Both branches had taken merge proof version 7. Version 7 is that
of `ownerWait`, and this item now has version 8. A version 8 proof needs each
of `continueOnError`, `ownerWait`, `differences` and `ciWorkflowsNotRead`. The
tests take away each one in turn, and the guard says Not known. The guard
refuses a version 7 proof, also when it holds all four. The design says beside
each field since which version the proof has it.

Mutation checks of the version and of the joined fields: 17 applied, 17
caught.

The full suite ran on commit `6b861744`: 8852 passed, 0 failed, 3 skipped, and
the node tests passed. Two merges came after it: words of SF-OWNER-LABEL-RULE-1
(`dbc88a52`), and `main` at `ed5c5540` (SF-PC-COPILOT-DENIALS-1). The touched
test files ran again on them.

**Round 3 (2026-12-25).** A second model family read commit
`3efe38dc` and found two ways around the check. Both let the whole guard allow
the merge. The new tests showed it before the change. Both are fixed.

1. `-ceq` does not see U+200B, so the runs of `ci<U+200B>.yml` counted as the
   runs of `ci.yml`. The guard now compares the commit, the workflow file, the
   status and the conclusion of each run character by character.
2. A hashtable literal ignores case, so the text of `ci.yml` was read as the
   text of `CI.yml`. The files at the head commit are now a list. Only the one
   entry with the exact path counts.

Siblings done: the commit and the name of a job, and the base branch against
the default branch. The choice of the CI workflow was exact already, and now
has a test. Siblings not done, with the reason for each: the commit of a
record, and the `type`, `encoding` and file name end in `MergeProofGitHub.ps1`.
They are in SF-ORDINAL-COMPARE-2, with the older compares.

Tests that ran: `OrdinalCompare` (new) 24 passed, on the last code. Before the
last test was added, `CoordinatorNoMerge` 126, `MergeProof` 277 and
`CiResultJob` 265 passed. The product code did not change after that.

Mutation checks: 20 applied, 18 caught. The two that were not caught change
which reason the guard gives for a status that only looks like `completed`. A
test for it is added, and both were applied again and caught. A compare of the
commit put back to `-ceq` was not tried: the commit is checked for its shape
first, so no input can show the difference.

CI found two failed tests on the way, and no product code was the cause.
`CiResult.Tests.ps1` loads the files of the reader one by one, and it did not
load `SameText.ps1`, where the compare now is. SF-ORDINAL-COMPARE-2 had a word
that no file here can have. Both are corrected. The pull request has the counts
of the full suite, the review and the security pass of the last commit.

The builder of that round did not list its mutations by name in this file. The
second reviewer applied these 8, and each was caught:

1. `-ceq` back on the path of the job runs;
2. `-ceq` back on the path of the workflow runs;
3. two entries at the head with the same path accepted;
4. the path at the head compared with `-eq`;
5. the base branch compared with `-ceq`;
6. the job name compared with `-cne`;
7. no length check in `Test-SfSameText`;
8. an `env` at the top of the workflow ignored.

**Round 3, the length of a reason (2026-12-25).** The status comment keeps only
whole reasons in its 1000 characters. The text for all 8 differences had 1181,
so the owner read only "The guard gave 2 more reasons." The lists of job names
had no limit either. The new tests showed each case before the change.

- `Join-SfGuardPart` joins a list inside a limit. It keeps whole parts, says
  how many more there are, and never cuts one. The three lists use it.
- When not even the first job name fits, the reason gives the count of jobs.
- Each reason of this check now says what the owner does.
- The three texts about the top of the workflow say "The CI workflow".
- The design says that the guard gives one kind of fault at a time.
- The review-traps skill has the new kind.

The other reasons of the guard were read for the same fault. None joins a list
of any length. Two were long for another reason:

- The text about the workflow files on main that the guard cannot read has up to
  587 characters. The guard gave it two times, so the second one hid the
  reasons after it. The reason for `CI result` on main is now one short
  sentence. The first reason still gives the files and what to do.
- The version has no limit: SF-GUARD-REASON-LENGTH-1.

Mutation checks: 19 applied, 19 caught, each with `CiResultJob`.

1. The limit removed.
2. The count of the rest wrong.
3. The first part dropped.
4. The list of `missingNeeds` with no limit.
5. The list of `continueOnError` with no limit.
6. The list of differences with no limit.
7. The text for "not even the first one fits" ignored.
8. The count in that text wrong.
9. One part over the limit gets a text about others.
10. The first part not kept when the caller gives no such text.
11. No room kept for the text about the others.
12. The separator not counted.
13. The limit 700 in place of 400.
14. No action for a missing need.
15. No action for the `if`.
16. No action for `continue-on-error`.
17. No action for a workflow with no `CI result` job.
18. The `env` text does not name the CI workflow.
19. The long text about the workflow files given two times again.

**Left open.** The run in `factory-sandbox` is SF-CI-RESULT-STEP-SANDBOX-1.
A step that wakes the coordinator needs a change of the guard's list
(SF-BOOTSTRAP-CI-WAKE-1).
