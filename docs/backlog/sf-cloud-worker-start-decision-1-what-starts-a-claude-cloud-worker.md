# SF-CLOUD-WORKER-START-DECISION-1: the owner decides which trigger starts a Claude cloud worker

**DECIDED.** Decided 2026-11-30 by the owner: choice A. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: owner decision (spend, and a secret).

> **Open board** | Closed since this list was last checked | 1 | **SF-CLOUD-WORKER-START-DECISION-1** | 2026-11-30. **The owner decided: a Claude cloud worker starts by the GitHub trigger on issue events** |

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

## Decided (2026-11-30)

The owner chose A: the GitHub trigger on issue events starts a Claude cloud
worker. `docs/design.md` sections 7 (How a worker starts) and 12 hold the
decision with its date. SF-WORKER-START-CLOUD-1 builds it and measures the
runs of one job against the spend limit. The owner can decide again after
that measurement.
