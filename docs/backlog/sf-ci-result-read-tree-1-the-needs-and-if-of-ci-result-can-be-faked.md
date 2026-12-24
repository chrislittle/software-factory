# SF-CI-RESULT-READ-TREE-1: a branch can fake the needs and the if of the CI result job for the guard

**DONE 2026-12-24.** PR: fix/sf-ci-result-step-1-changed-step-is-seen. Filed 2026-12-24 by SF-CI-CONTINUE-ON-ERROR-1 (review round 1). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-CI-RESULT-READ-TREE-1** | 2026-12-24. **The guard reads the name, the needs and the if of the CI result job from the tree of the workflow** |

## What it is

`Read-SfWorkflowJobs` reads `needs` and `if` of each job line by line. It
takes each line at the column of the job's keys as a key of the job. A value
in braces can go on at that column, so a line of a value reads as a key. The
last one wins. This defect is older than SF-CI-CONTINUE-ON-ERROR-1.

Measured on 2026-12-24 with the factory's own functions:

```yaml
  r:
    name: CI result
    needs: [lint]
    env: { A: 1,
    needs: [lint, tests]
    }
```

GitHub's `needs` for this text, by the rules of YAML, is `[lint]`. The merge
proof says `missingNeeds: []`, so the guard reads that `CI result` needs the
job `tests` too. If `tests` fails, `CI result` can pass. The same form fakes
`if: always()`. It is not measured that GitHub starts a run for this text.

`Read-SfWorkflowYaml` reads the same text into a tree and is not fooled:
`needs` is one key of the job, and the other is in `env`. Today the two
readers are compared on the job ids only.

The search for the CI workflow on main (`Get-SfMergeProofCiWorkflowPath`) uses
the line reader's `name` too.

The line reader is also wrong the other way (measured on 2026-12-24, review
round 2 of SF-CI-CONTINUE-ON-ERROR-1). A `needs` list whose dashes are at the
column of `needs:` reads as empty. That is common YAML. The guard then refuses
each merge and says that `CI result` does not need the jobs, which is false.
Until this item is done, the owner can indent the list.

Read `name`, `needs` and `if` of the job from the tree. If the tree reader
does not read the text, the answer is Not known. The bootstrap still needs
the line reader for the place of a new job.

**SF-CI-RESULT-STEP-1 may close this item**, because it reads the same job.
Change `docs/design.md` first.

## What it must prove

- Tests of the merge proof and the guard: the text above is refused and names
  `tests`. The same form for `if: always()` is refused.
- A `needs` list with its dashes at the column of `needs:` reads whole.
- The whole answer of the guard, not one field, on each real workflow sample.
- A job name `CI result` that is only in a value does not count as the job.
- Every workflow that the tests read today gives the same `needs` and `if`.
- A mutation check of each new rule (CLAUDE.md hard rule 12).

## Done (2026-12-24)

Closed by SF-CI-RESULT-STEP-1, in the same branch, because both read the same
job (`Private/bootstrap/CiResultJob.ps1`).

- The name, the `needs` and the `if` come from the tree. The search for the
  CI workflow on main and the bootstrap use the same functions. When the tree
  reader does not read the text, the answer is Not known.
- The text above is refused and names `tests`. The same form for `if` is
  refused. A name `CI result` that is only in a value is not the job.
- A `needs` list with its dashes at the column of `needs:` reads whole.
- The tests run the whole guard answer on each real workflow: the factory's
  own CI, the two recorded sandbox texts, and what the bootstrap writes. The
  guard allows each, also with its `needs` as lines at that column. Each
  gives the same `needs` and `if` as the line reader gave.
- `if` must now be exactly `always()`: `always() && false` refuses.

The tests and the mutation checks are in SF-CI-RESULT-STEP-1's Done section.
