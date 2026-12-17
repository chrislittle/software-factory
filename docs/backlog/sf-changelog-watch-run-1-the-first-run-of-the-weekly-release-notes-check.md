# SF-CHANGELOG-WATCH-RUN-1: the first run of the weekly release notes check, after the owner sets its secret

**OPEN.** Filed 2026-12-17 by SF-CHANGELOG-WATCH-1. Kind: owner action, then a run. It needs the owner's hands.

> **Open board** | Waiting on the owner | 20 | **SF-CHANGELOG-WATCH-RUN-1** | **The weekly release notes check has not run: it needs the secret COPILOT_GITHUB_TOKEN** |

## What is wrong

The agent job of `.github/workflows/changelog-watch.lock.yml` reads the
secret `COPILOT_GITHUB_TOKEN`. The factory repository has no such secret.
Without it, the gh aw jobs fail at each Monday run, and no comment is
posted.

## What to do

1. The owner makes the token that gh aw asks for, and sets it as the
   repository secret `COPILOT_GITHUB_TOKEN` of the factory repository. The
   Copilot AI credits of each run go on that account (200 for each run, 400
   for each day). The steps are on GitHub's gh aw pages; read them, with the
   date, before the owner does it. The token never goes into a file, a
   comment or a chat.
2. A session starts one run with the Run workflow button
   (`workflow_dispatch`), with the owner's go-ahead for that run.
3. Read the run, the list on the issue and the comment. Turn each finding
   of the comment into an item file.

## What it must prove

- The run id of one run by `workflow_dispatch`, in this item: the `notes`
  job wrote the list on the issue "Release notes: what changed for the
  factory", and the agent posted one comment there.
- The AI credits that the run used, from the run.
- A second run on the same day writes the same list again, and the agent
  posts one more comment. Record whether that is wanted, or whether the job
  must skip a window that it already wrote.
