# SF-BOOTSTRAP-TRIGGER-READ-1: the bootstrap reads some forms of a workflow's trigger wrong

**OPEN.** Filed 2026-12-24 by SF-CI-RESULT-STEP-1, from its review of commit `a312f1d2`. Kind: code.

> **Open board** | Open work | 40 | **SF-BOOTSTRAP-TRIGGER-READ-1** | **The bootstrap reads some forms of a workflow's trigger wrong, and can add a second CI workflow** |

## What it is

The bootstrap reads the trigger of each workflow from its lines
(`Read-SfWorkflowJobs`, `Private/bootstrap/CiWorkflow.ps1`). Four forms give a
wrong answer. Each one was run through `Read-SfWorkflowJobs` and `Get-SfCiPlan`
on 2026-12-24, on the code of commit `a312f1d2`.

1. **A comment after `types:`**, with `opened`, `synchronize` and `reopened`
   on the lines below. `Get-SfYamlListValue` reads the comment as the value.
   The reader then says that the trigger has a filter, and the plan stops.
2. **A trigger in brackets or braces on the line after `on:`**, such as
   `[push, pull_request]`. The reader does not see `pull_request`. The plan is
   then `new-workflow`: it adds `factory-ci.yml`, a second CI workflow.
3. **A filter in braces on the line after `pull_request:`**, such as
   `{ paths: [a] }`. The reader sees no filter, and the plan adds the job. A
   pull request that the filter leaves out then starts no run of the CI.
4. **A comment after `needs:`**, with the jobs on the lines below. It has the
   cause of form 1. No code uses this value today: the needs come from the
   tree.

None of the four can open the guard. The guard and the merge proof do not
read the trigger. The proof reads the `CI result` job from the tree
(`Read-SfWorkflowYaml`).

The tree reader already reads all these forms. One option is to read the
trigger from the tree too, so that one reader gives both answers.

## What it must prove

- A test for each of the four forms, through the plan of the bootstrap. Forms
  1 and 2 give the plan of the same trigger in block form. Form 3 stops, as a
  filter in block form does.
- A trigger that the reader cannot read is Not known. The plan then stops and
  never adds a second CI workflow.
- Each trigger form that the tests hold today gives the same plan as before.
- A mutation check of each changed condition.
