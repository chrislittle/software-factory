# SF-DECIDER-SPEND-1: nothing counts what the decider uses

**OPEN.** Filed 2026-12-28 by SF-DECIDER-WORKFLOW-1. Kind: code and design.

> **Open board** | Stage 1: pieces | 70 | **SF-DECIDER-SPEND-1** | **The decider uses the owner's Claude plan or API credit, and nothing counts the use or stops it at the owner's limit** |

## What is wrong

The settings file has `spendLimits.claudeApiUsdPerMonth`. The decider
workflow reads it for one rule only: with an API key and a limit of 0, no
model starts (`Get-SfDeciderModelState`). Above 0, nothing adds the cost of
the runs, so nothing stops the decider at the limit. The use of a Claude plan
(`CLAUDE_CODE_OAUTH_TOKEN`) has no limit in the settings file at all.

What limits the use today (design section 5, The two jobs of the decider
workflow): one start for each question, `--max-turns 10`, and a time limit of
10 minutes for the model step.

## What it must prove

- The design says first where the use is counted. State lives on GitHub, so a
  new workflow run can read it. It says what the count is when a run gives no
  cost (Not known, never 0).
- A Pester test: with the count of the month at or above
  `claudeApiUsdPerMonth`, the run starts no model, and the answer is not sure
  with that reason. With a mutation check.
- A Pester test: a count that cannot be read is Not known, and the design says
  what the run does then.
- The Settings screen of the app no longer says that nothing counts the spend
  (`PART_USED` in `src/app/index.html`), with a node test.
- The design says if a Claude plan gets a limit, and in which unit.
