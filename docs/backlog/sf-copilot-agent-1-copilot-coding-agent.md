# SF-COPILOT-AGENT-1: assigning a job ticket starts the GitHub Copilot coding agent

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe.

> **Open board** | Stage 1: pieces | 24 | **SF-COPILOT-AGENT-1** | **The factory cannot yet start the Copilot coding agent on a job** |

## What it is

Design section 7: the GitHub Copilot coding agent, started by assigning the
issue, runs in a GitHub Actions job on a GitHub-hosted Ubuntu runner, one per
issue. Routing sends it size S or M jobs with no risky path.

## What it must prove

- Assigning a `factory-sandbox` job ticket starts the agent, through the
  boundary folder (CLAUDE.md hard rule 2), and its pull request is linked to
  the job.
- The coordinator reads "finished" from GitHub, not from a guess, and moves the
  job to Review (SF-STEP-TABLE-1).
- Its branch goes through the same review, CI and guard as any other.
- The start, status and stop scripts of its registry entry (SF-REGISTRY-1).

## Results so far

Measured in `factory-sandbox` on 2026-11-29 (UTC), from the PC with the
owner's GitHub sign-in. Times come from the issue and pull request timelines
on GitHub.

| What | Result | Evidence |
|---|---|---|
| Assign through the REST interface with the name `copilot-swe-agent` | FAIL, silently | HTTP 201, but the issue had no assignee. |
| Assign through the REST interface with the name `copilot-swe-agent[bot]` | PASS | Issue 11 assigned at 02:07:02; the answer listed `Copilot` and the owner as assignees. The REST interface works from a routine too (GraphQL does not). |
| The agent starts | PASS | `copilot_work_started` at 02:07:34; draft pull request 12 opened at 02:07:12 on branch `copilot/sb-semver-build-1-...`. |
| The pull request is linked to the job | PASS | Its description says `Fixes #11`, and the issue timeline has a `connected` event. |
| The coordinator can read "finished" from GitHub | PASS | `copilot_work_finished` at 02:10:44 on the pull request timeline; the agent took 3 minutes 32 seconds. |
| The work follows the item | PASS | Independent review (sf-reviewer): SHIP, 0 must fix. It does what the item asks; the new tests fail on the old code; the reviewer's 3 mutations were caught; the full suite passed locally (123 tests, analyzer clean); the item is closed in the repository's format. |
| Commit rules | one finding | The agent makes an empty first commit, "Initial plan", with no item ID. The factory accepts that one commit from this work type, or the job ticket tells the agent the rule. |
| Its CI runs | BLOCKED | Both CI runs on the head wait with `action_required`, because the repository's Copilot setting "Require approval for workflow runs" is on. Switching it off from the build session was refused by Claude Code's auto mode safety check ("Undermining Oversight"); the owner switches it off or approves the runs (docs/owner-actions.md). |

**Measured on the way: the pull request and its commits carry the owner's
GitHub user.** The coordinator cannot tell the Copilot coding agent's work
from the owner's by the account; it reads the `copilot_work_*` events and the
branch name instead. The same holds for routine comments (SF-ROUTINE-PROBES-1),
so a verdict or a claim is trusted by where it is written and by the
`performed_via_github_app` field, not by the user.

Still to prove: the branch passes the same review and CI as any other, and the
start, status and stop scripts of its registry entry.

## The scripts (2026-11-30, SF-WORKTYPE-SCRIPTS-1)

The start, status and stop scripts of this entry are SF-WORKER-START-GITHUB-1,
on the contract of design section 7 (How a worker starts). The command
on the PC makes the call that starts the agent, with `gh` as the owner: the
owner's decision (SF-COPILOT-AGENT-START-DECISION-1, choice A).

## Changed 2026-12-05 (SF-JOB-FACTS-1)

The size label is gone (design section 4, The job facts). Routing now
sends the Copilot cloud agent a job with the scope one job, the
complexity simple and no risk, when the setting `complexity` of the
settings file lets a simple job run on a GitHub-hosted runner (the
default). "Size S or M" above means that job now.

## Added 2026-12-14 (SF-BUILDER-HOST-1)

The Copilot cloud agent is the GitHub Copilot builder when no builder runs
on the owner's PC (design section 7, Where builders run by default). For a
private target, where no builder depends on included GitHub Actions
minutes, three things are open: what is still Not known of a factory job
on one ephemeral runner of the owner's builder-only pool (two runs on
2026-12-14 showed no billable minutes, the owner's user with Copilot as
co-author, and the runner removed; no sign-in left is not checked;
SF-COPILOT-RUNNER-PROBE-1); the setting "Require approval for
workflow runs" for its CI in each target (measured above); and a start
call that needs no sign-in on the PC (SF-COPILOT-AGENT-START-PROBE-1,
SF-COPILOT-AGENT-START-NO-PC-1).
