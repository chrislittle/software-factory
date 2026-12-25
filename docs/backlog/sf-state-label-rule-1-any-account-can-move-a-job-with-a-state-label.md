# SF-STATE-LABEL-RULE-1: any account with write access can move a job with a state label

**OPEN.** Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1. Kind: design and code.

> **Open board** | Stage 1: pieces | 117 | **SF-STATE-LABEL-RULE-1** | **A worker can change the state of a job, because the factory reads the state labels and the risk label as plain labels** |

## What it is

SF-OWNER-LABEL-RULE-1 made the owner wait, the round and the work type count
only by who made the label event. The state labels (`factory:ready`,
`factory:building`, `factory:review`, `factory:ci`, `factory:merged` and
`factory:stopped`), the `risk:` label and the job fact labels are still read
with no such rule (`Get-SfJobLabelState`). So a worker can:

- set `factory:ci` and skip the Review stage. The guard still needs the
  review record for the exact commit, so this alone merges nothing;
- set `factory:merged` or `factory:stopped`, and the job stops with no word
  to the owner;
- remove `risk:risky`. The branch risk step writes it again at Building and
  at Review only.

Some state labels are written by the owner, by the coordinator and by the
merge command, so the list of who may write each one is longer.

## What it must prove

- The design first: who may set and remove each state label, the `risk:`
  label and each job fact label.
- Step table tests for each label: a change by a worker's account, and one
  through a GitHub App, wait for the owner. A change by the owner, the
  coordinator or the merge command goes on.
- The rule uses `Get-SfLabelEventList` and no second parser of events.
- A mutation check of each new rule.
