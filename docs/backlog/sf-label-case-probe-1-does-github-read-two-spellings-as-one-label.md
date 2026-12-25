# SF-LABEL-CASE-PROBE-1: whether GitHub reads label names that differ only in case as one label is not verified

**OPEN.** Filed 2026-12-24 by SF-RISK-LABEL-CASE-1. Kind: probe, then code if the probe says so.

> **Open board** | Open work | 30 | **SF-LABEL-CASE-PROBE-1** | **Not verified: a repository that already has Factory:Ready can give that name back, and the coordinator then does not know the state** |

## What is wrong

No document or measurement in this repository says how GitHub compares label
names. SF-RISK-LABEL-CASE-1 could not read the GitHub documentation from its
session. The risk label is safe with both answers. The other labels are not,
if GitHub reads the two spellings as one label and keeps the older spelling:

- The bootstrap makes no `factory:ready` label when the target has
  `Factory:Ready` (`New-SfBootstrapPlan`, `-notcontains`).
- The coordinator writes `factory:ready`, `worker:<type>`, `round:<n>`,
  `scope:one-job` or `complexity:simple`, and GitHub gives the older spelling
  back. The step table reads the first three with their case, so the state is
  Not known or the work type is missing. The value of a scope or complexity
  label must have its case too, so that fact is Not known.
- The coordinator removes a label by its exact name. An answer HTTP 404
  counts as removed (`Set-SfCoordinatorLabels`).

## What it must prove

- A probe in `factory-sandbox`, with the answers of GitHub kept in this item.
  Make the label `Probe:Case`. Then make `probe:case`, add `probe:case` to an
  issue that has no label and to one that has `Probe:Case`, read the names
  back, and remove `probe:case`.
- The documentation page that states the rule, with the date it was read, or
  a sentence that no page states it.
- If GitHub reads the two as one: the design says what the factory does with
  a label of the target in another case, first in the design. For example,
  the bootstrap names it and stops. A Pester test runs the bootstrap on a
  target that has `Factory:Ready` and `Worker:<type>`.
- If GitHub reads them as two labels: design section 4 says so with the
  source.
