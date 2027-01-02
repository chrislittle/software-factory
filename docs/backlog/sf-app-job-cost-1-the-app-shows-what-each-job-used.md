# SF-APP-JOB-COST-1: the app shows what each job used

**OPEN.** Filed 2027-01-02 by the owner's request. Kind: probe, then design and code.

> **Open board** | Open work | 167 | **SF-APP-JOB-COST-1** | **The owner cannot see how much of the Claude or GitHub Copilot allowance one job used** |

## What is wrong

The job details in the app show who worked on a job and when. They do not show
what the job used. The owner cannot see that one job used much more than the
others, or that a model choice costs more.

The time from start to merge is not part of this item: SF-APP-TRENDS-DATA-1 has
it. The limits are not part of it: SF-DECIDER-SPEND-1 has the decider, and
SF-ACTIONS-SPEND-1 has the GitHub Actions minutes. This item only shows the use.

The idea comes from the same open source add-on as SF-FACTORY-EVALS-1. Its
README, read on 2027-01-02, says that it adds up the tokens of each agent from
the session files on the PC, and multiplies them by a price table. Work in the
cloud leaves no session file on the PC, so the factory needs another source.

## What to measure first

For each place where a worker runs, a probe answers: can the worker, or the
factory, read what the session used? It is not verified for any of them.

- a Claude Code cloud scheduled task;
- Claude Code in a GitHub Actions job (the decider, and the builder there);
- a worker on the owner's PC;
- the GitHub Copilot cloud agent and GitHub Copilot CLI.

## What to decide first

- **The unit.** A Claude plan has no price for each job. The page must not show
  an amount in dollars that the owner never pays. Tokens, or the unit that the
  product itself reports, are the safe choices.
- **Where the record lives.** On GitHub, with the job (hard rule 3). A worker
  that reports its own use can be wrong, so the record says who reported it.

## What it must prove

- The record has a schema and a sample, and a schema change has its entry in
  `docs/schema-changes.md` (hard rule 1).
- A node test: the job details show the use of each worker and the total. When
  one worker has no record, its line says Not known, and the total says that it
  is not complete. Nothing shows 0 for a use that nobody measured.
- A job with two rounds counts each round one time. A record that is posted two
  times counts one time.
- One real sandbox job shows its use in the app, and the value agrees with what
  the product's own page shows for the same session.
