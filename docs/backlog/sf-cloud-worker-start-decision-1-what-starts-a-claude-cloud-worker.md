# SF-CLOUD-WORKER-START-DECISION-1: the owner decides which trigger starts a Claude cloud worker

**OPEN.** Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: owner decision (spend, and a secret).

> **Open board** | Waiting on the owner | 21 | **SF-CLOUD-WORKER-START-DECISION-1** | **A Claude cloud worker can start by a GitHub trigger or by the API trigger: one uses more runs, the other needs a secret** |

## What it is

Design section 7 (How a worker starts). A Claude cloud worker is a cloud
scheduled task (formerly a routine) with a fixed prompt. Two triggers can
start it (https://code.claude.com/docs/en/routines.md, read 2026-11-30).

## The choices

| Choice | How it works | What it costs |
|---|---|---|
| A (recommended): the GitHub trigger on issue events | Each issue event of the target starts one run of each cloud worker task. The run reads the job ticket and starts only for its own start record. | No secret. More runs of the owner's plan: the page lists filters for pull requests only, so a run starts for each issue event. Events over the hourly caps are dropped. |
| B: the API trigger | The coordinator sends one POST to the task's `/fire` address after it writes the start record. | Only the named task starts, at most 30 times an hour. The coordinator's host holds the task's bearer token, a secret. On the GitHub Actions host, any account with write access can read a repository secret (design section 14.5). |

**Recommendation: A** for the first sandbox run, because it needs no secret
and the coordinator already starts this way. Measure the runs of one job
against the spend limit, then decide again.

## What it must prove

- The owner's answer is in `docs/design.md` section 12 and section 7, with
  the date.
- SF-WORKER-START-CLOUD-1 builds the choice and measures the runs of one
  job.
