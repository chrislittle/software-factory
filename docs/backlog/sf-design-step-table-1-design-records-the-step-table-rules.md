# SF-DESIGN-STEP-TABLE-1: the design records the rules the step table follows

**DONE 2026-11-29.** PR: feat/sf-step-table-1-the-step-table. Filed 2026-11-29 by SF-STEP-TABLE-1. Kind: docs.

> **Open board** | Closed since this list was last checked | 1 | **SF-DESIGN-STEP-TABLE-1** | 2026-11-29. **The design now says how a step stays safe to run again, how rounds count, and what the guard's answer does** |

## What it is

SF-STEP-TABLE-1 could not change `docs/design.md`: another open branch owned
it then. The step table follows these rules, and the design must say them
(sections 4 and 5):

- The status comment holds one fenced json block (schema `job-status`)
  between `<!-- software-factory:job-status -->` and
  `<!-- /software-factory:job-status -->`, under plain lines for the owner.
  Nothing after the end marker is read.
- `factory:needs-owner` is a flag beside the state label, not a state: the
  job keeps its state, and the step table does nothing while the flag is set.
- Each step writes its labels first, then starts its worker or opens its
  pull request, then writes the status. The merge call goes before the
  Merged label. A worker start is keyed by its kind, its round and the
  commit it starts from.
- A review verdict counts only for the head commit, and only when the
  boundary trusts its source (SF-VERDICT-SOURCE-1).
- After the guard allows, a coordinator that may not make the merge call
  leaves the job at CI. The status says it waits for the merge call.
- A run that does not hold the lock does nothing, not even the needs-owner
  label.
- A guard refusal with a check the guard could not read (outcome
  notKnown), or with no commit, makes the job wait for the owner. A refusal
  of checks the guard read only waits.

## What it must prove

- `docs/design.md` sections 4 and 5 say each rule above, and agree with
  `src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1` and its tests.

## Done (2026-11-29)

Done in the SF-STEP-TABLE-1 branch, in its fix round. `docs/design.md`
section 5 now has these paragraphs after the step table: "How a step stays
safe to run again", "Rounds", "Waits for the owner", "The guard's answer" and
"The status comment". They agree with
`src/SoftwareFactory/Private/steps/Get-SfNextStep.ps1` and
`tests/unit/StepTable.Tests.ps1`. The text sits after the step table rows,
away from the merge proof wording that the open branch
feat/sf-guard-1-the-guard changes. Docs only: no tests and no mutations.
