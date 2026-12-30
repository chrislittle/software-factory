# SF-ACTIONS-HOST-PR-SANDBOX-1: a sandbox run shows that a cloud builder's pull request gets its CI with no approval

**OPEN.** Filed 2026-12-28 by SF-ACTIONS-HOST-PR-1. Kind: probe. It needs the owner's yes, because a cloud run uses the owner's Claude plan.

> **Open board** | Stage 1: pieces | 15 | **SF-ACTIONS-HOST-PR-SANDBOX-1** | **No run in the public sandbox shows that a cloud builder's pull request gets its CI with no approval, and that the job then goes on** |

## What it is

On every host the Claude cloud builder opens the job's pull request with
`Open-SfJobPullRequest` (design section 14.5, Who opens the job's pull
request). The unit tests use a model of GitHub. One old measurement exists: on
2026-11-29 in `factory-sandbox`, which was private then, a cloud builder opened
a pull request, and `CI result` passed on both runs (SF-CLOUD-BUILDER-1).

Nobody has measured the command in a cloud session, or a pull request of a
cloud builder in a public repository.

## The steps

Do the steps in `factory-sandbox-public`, after SF-FIRST-RUN-SANDBOX-1 made it
ready. The GitHub Actions coordinator is its host.

1. Check that the cloud worker task of the Claude cloud builder has the prompt
   text of `src/routines/cloud-worker.prompt.md` with the command
   `Open-SfJobPullRequest`. Check that the builder definition of the target is
   the one that the bootstrap writes now.
2. Let the coordinator start the builder for one job. Do nothing by hand.
3. When the builder's end record is on the job ticket, read the pull request.
   Record its author, if the author is a bot, its head commit and its text.
4. Read each workflow run of the head commit. Record the event, the status and
   the conclusion of each run. Record if a run waits for an approval.
5. Read the runs of the coordinator workflow. Record that the pull request
   started none (SF-ACTIONS-HOST-PRT-POLICY-1), and which event started the
   next one: the end record, or the finished CI run.
6. Let the reviewer give SHIP. Record that the job moves to CI, and that the
   coordinator made no pull request.
7. In a second job, let the reviewer say FIX FIRST. Record that the builder of
   round 2 finds the open pull request, and that one pull request exists.
8. For the job with no pull request: make a job branch by hand and put the job
   at Review with a SHIP, with no pull request. Record the reason on the job
   ticket. Then do what the reason says. Record that the job goes on to CI.
9. Optional: in a workflow with the four permissions of the coordinator
   workflow, send one POST for a pull request. Record the HTTP status that
   GitHub gives.
10. Optional: with the setting "Allow GitHub Actions to create and approve
    pull requests" on for the test, open one pull request with `GITHUB_TOKEN`
    and `pull-requests: write`. Record the status and the conclusion of its CI
    run before an approval. Then turn the setting off again.

Write no account name and no id into this file (CLAUDE.md hard rule 11).

## What it must prove

- The pull request of the cloud builder gets a CI run with no approval, or the
  design section 14.5 says what it needs.
- The end record and the finished CI run each start a coordinator run. No run
  moves the job before the builder's end record.
- One pull request exists for each job, also after a fix round.
- The wait with no pull request shows the reason of the step table, and the
  owner's two steps end it.
- Each result is in design section 14.5, with its date.
