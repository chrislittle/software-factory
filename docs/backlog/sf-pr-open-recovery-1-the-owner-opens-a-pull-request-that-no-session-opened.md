# SF-PR-OPEN-RECOVERY-1: on the GitHub Actions host, the owner opens the pull request when no reviewer's session opened it

**OPEN.** Filed 2026-12-31 by SF-CI-AFTER-REVIEW-1. Kind: design and code.

> **Open board** | Open work | 159 | **SF-PR-OPEN-RECOVERY-1** | **On the GitHub Actions host, a job waits for the owner after SHIP when the last reviewer's session stopped, or when the factory was paused, before the pull request opened** |

## What it is

The session of the last reviewer opens the pull request of a job (design section
14.5, Who opens the job's pull request). The coordinator on GitHub Actions
cannot: the CI of its pull request waits for an approval. In these cases no
session opens it, and the owner must:

- the session stops after its verdict and before the command;
- the command cannot read GitHub, or GitHub refuses the pull request;
- the factory is paused when the last verdict comes;
- the job waits for the owner when the last verdict comes;
- a reviewer's task still has an older prompt.

One small race has the opposite result (found by the review, traced and not run).
Two sessions run the command at the same moment. The newest one fails and writes
its note, and the other one opens the pull request. A coordinator run between the
two can set `factory:needs-owner` with an old reason. It merges nothing, and the
steps of the owner end it. The design must say how the label goes away.

The job ends in one correct state, and the reason holds the steps. The cloud
scheduled task host does not have this gap: its coordinator opens it.

## Ways to look at first

- The coordinator starts one short cloud session that runs only
  `Open-SfJobPullRequest`. It costs one session for each such job, and it needs
  its own start record and a limit of one try.
- The factory's own GitHub App opens it from the workflow. This needs the
  owner's hands and a branch scan (SF-ACTIONS-HOST-MERGE-1).
- Keep the step of the owner, and measure how often it occurs first
  (SF-ACTIONS-HOST-PR-SANDBOX-1).

## What it must prove

- The decision, in design section 14.5, with its cost in sessions.
- Each case of the list above ends with one open pull request and no act of the
  owner, or the design says why the owner acts.
- A kill-resume test for each new write. No case starts sessions in a loop.
