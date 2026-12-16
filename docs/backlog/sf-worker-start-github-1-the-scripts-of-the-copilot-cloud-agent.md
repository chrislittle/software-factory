# SF-WORKER-START-GITHUB-1: the start, status and stop scripts of the Copilot cloud agent, and what writes its end record

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code and sandbox run. The call is decided (SF-COPILOT-AGENT-START-DECISION-1, choice A): the command on the PC of SF-WORKER-START-PC-1 runs the start script.

> **Open board** | Stage 1: pieces | 51 | **SF-WORKER-START-GITHUB-1** | **A start record for the Copilot cloud agent starts nothing, and nothing writes the agent's end record** |

## What it is

Design section 7 (How a worker starts), the place `github-hosted-runner`.
SF-COPILOT-AGENT-1 measured the call that starts the Copilot cloud agent
(formerly Copilot coding agent), and what GitHub records while it works.
This item builds the scripts on the contract of SF-WORKTYPE-SCRIPTS-1:

- start: one POST that assigns the job ticket to `copilot-swe-agent[bot]`,
  through the boundary folder (CLAUDE.md hard rule 2);
- status: the `copilot_work_started` and `copilot_work_finished` events of
  the pull request's timeline;
- stop: what stops the agent (not verified).

## What it must prove

- A kill-resume test: a second start for one start record makes no second
  assignment, and answers `already-running`.
- What writes the end record of the agent, with an account that counts
  (SF-BUILDER-SOURCE-1), and a test that a job moves to Review from it.
- How the agent's branch `copilot/...` becomes `factory/job-<n>`, or how
  the coordinator reads a job on the agent's branch. The call has a
  `base_branch` field and no field for the name of the new branch (GitHub's
  page, read 2026-11-30).
- The `model` field of the call takes the model of SF-MODEL-CHOICE-1.
- How a review by Copilot code review is asked for, after the review
  bake-off (design section 5).
- A mutation check for each rule.
- One sandbox run: a job from Ready to Review with the Copilot cloud agent.

## Note from SF-COPILOT-AGENT-START-NO-PC-1 (2026-12-15)

The owner decided on 2026-12-15 that a factory workflow makes the start
call, with the owner's fine-grained token, not the command on the PC (design
section 7, How the Copilot cloud agent starts). SF-COPILOT-AGENT-START-NO-PC-1
built the start: the label `start:copilot-cloud-agent`, the workflow
template, `Invoke-SfCopilotAgentStart`, and the three script templates. Its
claim gives the kill-resume proof of the first point above. Its status
script answers `not-known` and its stop script answers `failed`. What stays
here: the status from the agent's events, the end record, the branch, the
model, the review, and whether a second assignment in round 2 starts a new
session while Copilot is still an assignee (not verified). The PC start is
only an opt-in for PC builders, and the PC command does not run these
scripts.

Review round 1 of SF-COPILOT-AGENT-START-NO-PC-1 added a rule: the start
script reads the assignees first. While `Copilot` is an assignee, it answers
Not known and makes no call, because an answer that names `Copilot` cannot
show a new start. So a round 2 builder of the Copilot cloud agent does not
start yet. This item must give round 2 a start that can be proven: for
example, the end of round 1 removes the assignee, or a measured answer
shows a new session. A remove-then-add in the start script is not proven
safe to run again.

## Note from SF-WORKER-START-PC-1 (2026-12-05)

SF-WORKER-START-PC-1 listed the call that starts the Copilot cloud agent
with `gh` as the owner. It did not build it: the call needs the map from a
job to the agent's branch and pull request, and an end record from those
events, which this item builds. So that call stays in this item.

## Note from SF-OUTSIDE-FINDINGS-1 (2026-12-16)

- The `model` field of the assignment call works: SF-MODEL-CHOICE-1 has
  the measurement (issue 128 of this repository).
- A fix round after a failed CI run is SF-COPILOT-FIX-ROUND-1. It needs the
  answer of this item to "does a second assignment start a new session".
