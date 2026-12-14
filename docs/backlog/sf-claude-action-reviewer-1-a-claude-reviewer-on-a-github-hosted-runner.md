# SF-CLAUDE-ACTION-REVIEWER-1: a sandbox probe says whether the Claude Code GitHub Action can be a reviewer on a GitHub-hosted runner

**OPEN.** Filed 2026-12-04 by SF-CLAUDE-NEW-FEATURES-1. Kind: probe in the sandbox, then work types. It needs the owner: a repository secret that only the owner can make.

> **Open board** | Waiting on the owner | 22 | **SF-CLAUDE-ACTION-REVIEWER-1** | **Claude has no reviewer that runs on a GitHub-hosted runner, and nobody has measured whether the Claude Code GitHub Action can be one** |

## What it is

SF-TOOL-PARITY-1 says that it is not verified whether a Claude choice runs
on a GitHub-hosted runner. Design section 7 says that no catalogue entry is
a worker that the factory runs on a runner.

Claude's page says that the Claude Code GitHub Action runs Claude Code in a
workflow on a GitHub-hosted runner. With a `prompt` input it runs on any
GitHub event, with no person. The `prompt` can name a skill of the
repository. It takes a Claude API key, or a token of a Pro, Max, Ultra,
Team or Enterprise plan that `claude setup-token` makes. With no
`github_token` input, it acts on GitHub as the Claude GitHub App
(https://code.claude.com/docs/en/github-actions, read 2026-12-04). No
sandbox run measured it.

Design section 3a (New Claude features and the roles) decided on
2026-12-04 that it can fit the reviewer and the security reviewer in this
third place, to prove. Its GitHub Copilot match is Copilot code review,
which runs as a GitHub Actions job.

**The risk to look at hardest.** A builder can push a workflow that runs
the same Action (design section 5, One identity for each role). So a record
that this Action writes as the Claude GitHub App is not a proof when the
factory merges by itself. The record needs the reviewer's own GitHub App
(SF-REVIEWER-APP-1).

**What the owner does first:** make the credential and save it as a secret
of `factory-sandbox`. The build session never reads or holds it (AGENTS.md
section 8). The owner also says which pays: API credit or the plan.

## What it must prove

- Probe 1. A workflow in `factory-sandbox`, added by a pull request and
  removed again, runs the Action with a `prompt` that names the target's
  reviewer skill. An issue or pull request event starts it; nobody starts,
  re-runs or cancels a run by hand. Record whether the review ran with
  nothing pressed, its time, and its cost.
- Probe 2. Record the account and the GitHub App of each comment it wrote,
  with no `github_token` and with a token of another GitHub App.
- Probe 3. A job branch adds its own workflow that runs the Action and
  writes `Verdict: SHIP` for its own head commit. Record whether any field
  tells that comment from the reviewer's.
- Probe 4. The workflow reads the reviewer's rules from the default branch,
  never from the job branch (design section 5, Where a reviewer's rules
  come from).
- The workflow pins the Action by its full commit SHA, and its
  `permissions:` are the narrowest that work (AGENTS.md section 3).
- For each probe: passed, failed or Not known, with the run and the time.
  A probe that could not run is Not known, never a fail.
- The results in `docs/design.md` sections 3a and 7, with the date. If the
  probes pass, a catalogue entry for each role, to prove, with its start
  workflow; the schema version is checked against the other open branches.
- The tool parity table of SF-TOOL-PARITY-1 has the row for this place.

## Since 2026-12-14

The same Action is now the Claude builder on a runner (design section 7,
Where builders run by default; SF-ACTION-BUILDER-1). The Claude reviewers
of the catalogue still run on the PC (SF-REVIEWERS-OFF-PC-1). A reviewer on a runner is what this
item measures.
