# SF-CI-CONTINUE-ON-ERROR-1: a CI job with continue-on-error can fail while the CI result proof reads it as passed

**DONE 2026-12-24.** PR: fix/sf-ci-continue-on-error-1-guard-refuses-it. Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-14). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-CONTINUE-ON-ERROR-1** | 2026-12-24. **The guard refuses a merge when a job of the CI workflow has continue-on-error, on the job or on a step, and names the job** |

## What it is

The guard checks that the `CI result` job on the head commit needs every
other job (`src/SoftwareFactory/Private/bootstrap/CiWorkflow.ps1`). It does
not see a job with `continue-on-error: true`. The review says such a job's
result is success when it failed; that is not verified here against
GitHub's documentation. It also does not see a test step that cannot fail.

Both need a change under `.github/**`, which is risky by default, so the
security reviewer is the control. A test script outside `.github` can also
be made empty; then the reviewer is the only control. The workflow reader
finds `always()` by a text match; it answers Not known for a shape it does
not know.

The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-14) asks for:

1. `Get-SfCiResultJobState` reports any job with `continue-on-error`, and
   the guard refuses it.
2. The security reviewer's checklist names both checks: no
   `continue-on-error` on a job that `CI result` needs, and no test step
   that cannot fail.

## What it must prove

- GitHub's documentation page for `continue-on-error` and job results, read
  with the date.
- Guard tests: a workflow with `continue-on-error: true` on a needed job is
  refused; on the job level and on the step level; `false` passes.
- A mutation check of the refusal (CLAUDE.md hard rule 12).
- The security reviewer template holds the two checks, with a test.

## Done (2026-12-24)

**What changed.**

- The guard refuses a merge when a job of the CI workflow at the head commit
  has `continue-on-error` on the job or on a step. It names each job, the
  `CI result` job too. Only the plain word `false` passes.
- Merge proof version 6: `ciResultJob.continueOnError` holds the job ids, or
  null when the factory cannot read it. Null refuses as Not known.
- A new reader, `Read-SfWorkflowYaml`
  (`src/SoftwareFactory/Private/bootstrap/WorkflowYaml.ps1`), reads the whole
  workflow into a tree. It accepts only the YAML shapes that it knows. The
  design (section 5, How the factory reads a workflow for the guard) lists
  the shapes that it does not read.
- The bootstrap names each such job in Your actions, also when it adds the
  `CI result` job. The readiness check says Not known when the factory cannot
  read it. The words "Change the job by hand" are now "Change the workflow by
  hand", because the job to change can be another job.
- The security reviewer's agent definition for a target, and the factory's
  own security-review skill, name the two checks.

**GitHub's documentation.** Read 2026-12-24 from the page source in
`github/docs` at commit `4810584fb4e8cbac9a162cda0bdcad0b35de0dea`. The pages
Workflow syntax and Contexts say that a failed step with the key gets the
conclusion `success`, and that the key on a job lets the workflow run pass.
They do not say what `needs.<job_id>.result` is for a failed job with the key
on the job. That is **not verified**. The refusal does not depend on it.

**Tests.** `tests/unit/CiContinueOnError.Tests.ps1` (new, 158 cases): the
values, the forms of the key, anchors and aliases, the same words in a place
that does not count, the shapes that are Not known, and real workflows. New
cases in `Guard`, `GuardAttacks`, `MergeProof`, `Bootstrap`, `FactoryReady`
and `ActionsBootstrap`. By hand, not in the suite: 89000 random changes of
three workflows, each read by this reader, by PyYAML 6.0.3 and by the npm
package `yaml`. For each text that this reader accepted and the other reader
accepted too, the two named the same jobs. The last 12000 ran on the final
reader. The first full suite run found six .NET calls in the reader that are
not on the allow-list of the no-merge-call gate. The reader was changed to do
without them; the allow-list was not changed.

**Mutation checks.** 73 applied, 73 caught: each new refusal of the guard, each field of the proof,
each shape that the reader refuses, and the time limit for aliases. The first
run had survivors. Each got a test, or its check was removed because no text
could reach it.

**Left open.**

- SF-CI-CONTINUE-ON-ERROR-SANDBOX-1: the sandbox run, and what `CI result`
  reads for a failed job with the key on the job.
- SF-CI-CALLED-FILES-1: a reusable workflow or an action that the CI uses is
  not read.
- SF-CI-RESULT-STEP-1 (filed before): the step of the `CI result` job.
- SF-CI-RESULT-READ-TREE-1: the older line reader can be fooled about `needs`
  and `if` of the `CI result` job. SF-CI-RESULT-STEP-1 may close it.
- SF-ORDINAL-COMPARE-2: the older exact comparisons of the guard and the merge
  proof do not see some hidden characters.

**Review round 1 (commit `ecb1af0`: FIX FIRST).**

1. The walk through aliases called itself for each alias. A chain of 5000
   stopped with an error, so the merge proof threw and did not write null.
   Fixed: the walk holds its own list, and a limit of 100000 nodes for all
   jobs of the file gives Not known. The search for the same kind found slow
   work in both readers: 34 seconds for one line of 250000 characters in
   brackets, and 40 seconds in the line reader for 15000 jobs. Fixed: a text
   of more than 200000 characters, or a line of more than 20000, is Not known,
   and the line reader does not copy the text for each job. The slowest of ten
   hostile texts near these limits took 12 seconds (by hand, not in the suite).
2. `false` with U+200B or U+00AD in it passed as `false`. Fixed, also for the
   four key names that the walk leaves out, and for an empty list item.
3. The guard's Not known reason now says how to write the workflow. No schema
   field changed. The reason does not name the line; the bootstrap does.
4. Filed: SF-CI-RESULT-READ-TREE-1.
5. Filed: SF-ORDINAL-COMPARE-2.
6. The review-traps skill has the three new kinds, and the powershell-traps
   skill has the comparison.
7. A service with the id `continue-on-error` made the guard refuse each merge.
   The walk left out key names at any depth. Now it leaves out a name only at
   the place where GitHub lets the writer choose the names. Each heading of
   GitHub's page Workflow syntax was checked for such a place. `secrets` of a
   job had the same defect. The old rule was also too wide: it left out `env`
   under `defaults`, `outputs` and `strategy` in a step, and `with` in a
   service. The value of each service is read.
8. A CI result job with a broken name, for example with no end quote, gave "no
   CI result job". It is Not known now, when the tree reader does not read the
   file. The merge proof's search for the CI workflow on main still uses the
   line reader alone (SF-CI-RESULT-READ-TREE-1).

Tests of the round: 38 new cases in `CiContinueOnError` and 2 in `MergeProof`.
The new cases of each finding were seen to fail on the old code. 25000 more
random changes, with the rule by place in both other readers: no job missed
and no wrong job. Mutation checks of the round: the whole list ran
again on the new code: 107 applied, 107 caught, 38 of them for the rules of
this round. One survived at first (one anchor at two places), and its test was
corrected. The change that stops the copy of the text for each job has no
test: it changes the time only.

The first full run of the round failed on two tests. `CiResult.Tests.ps1`,
which came with main, loads `CiWorkflow.ps1` alone, and now loads
`WorkflowYaml.ps1` too. The other is SF-PC-SESSION-VARIABLE-FLAKE-1.

**After review round 2** (SHIP on 2e6d3eca).

1. The review found that a `needs` list with its dashes at the column of
   `needs:` reads as empty. This was so before this item. It is a case of
   SF-CI-RESULT-READ-TREE-1 now.
2. CI failed on the pull request at 1fbea770, and the local suite had passed.
   CI tests the branch merged with main. SF-STRANGER-RUNS-1 had made two
   parameters of `Get-SfCoordinatorWorkflowPlan` mandatory, and one test of
   this item called it the old way. Main is merged in and the test is
   corrected.
3. A second reviewer found no way past the check at 1fbea770, and one LOW
   finding. The reader took any escape in a double-quoted text, also one that
   YAML does not have ("\q"). It now takes only the escapes of YAML 1.2.2. Any
   other one is Not known. There are 6 new cases that are Not known, and 3
   that still read.
   Mutation checks: 7 applied, 7 caught (6 for the escapes, 1 for the
   corrected test of point 2).
