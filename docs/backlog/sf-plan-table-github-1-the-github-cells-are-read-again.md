# SF-PLAN-TABLE-GITHUB-1: a session that can open GitHub's documentation fills the plan cells that say "Not verified"

**OPEN.** Filed 2026-12-24 by SF-PLAN-TABLE-1. Kind: docs.

> **Open board** | Open work | 22 | **SF-PLAN-TABLE-GITHUB-1** | **The table of plans does not say which GitHub Copilot plan the cloud agent and Copilot CLI need, because no page was read** |

## What is wrong

SF-PLAN-TABLE-1 wrote `docs/plans.md` in a cloud session. The network of
that session refused docs.github.com. So each GitHub cell keeps a fact that
the factory read before, with its old date, or says "Not verified".

An owner with only GitHub Copilot is hit most. The table cannot tell this
owner which plan the builder needs.

## What to do

Open each page from docs.github.com on the day of the work. Fill the cell,
or keep "Not verified" when no page says it:

- the GitHub Copilot plan of the Copilot cloud agent, when an issue is
  assigned to it;
- the GitHub Copilot plan of Copilot CLI, on a PC and in a GitHub Actions
  job;
- the GitHub plan of Copilot code review, for a public and a private
  repository;
- the GitHub plan of code scanning, for a public and a private repository;
- the GitHub plan of a ruleset, of branch protection, of a GitHub App that
  the owner makes, and of issues, labels and pull requests.

Read these pages again too, and change the date. The facts are from
2026-11-29 to 2026-12-15:

- GitHub's plans;
- Deployments and environments;
- GitHub Actions billing;
- About Copilot code review;
- About Copilot cloud agent;
- Agent tasks (REST).

## What it must prove

- Each GitHub and GitHub Copilot cell of `docs/plans.md` that starts with
  "Not verified", and does not say that the factory does not use the thing,
  either names a page with the date of the work, or the Done
  section says which pages were read and do not say it.
- `tests/unit/PlanTable.Tests.ps1` stays green.
- The short answer in `docs/plans.md` agrees with the changed cells.
