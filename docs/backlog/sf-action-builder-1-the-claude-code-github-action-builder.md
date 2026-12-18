# SF-ACTION-BUILDER-1: the Claude Code GitHub Action builder builds one job on a GitHub-hosted runner

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: design, code and probe in the sandbox. It needs the owner: a repository secret that only the owner can make.

> **Open board** | Stage 1: pieces | 48 | **SF-ACTION-BUILDER-1** | **The second choice of Claude builder, Claude Code in a GitHub Actions job of the target, is not built** |

## What it is

The owner decided on 2026-12-14 that no builder runs on the PC by default
(design section 7, Where builders run by default; SF-BUILDER-HOST-1). For
an owner with Claude, the default builder of every target is the Claude
cloud builder in Anthropic's cloud (SF-CLOUD-BUILDER-1). The second choice
is Claude Code in a GitHub Actions job of the target, through the Claude
Code GitHub Action.
It signs in with the secret `CLAUDE_CODE_OAUTH_TOKEN`, which the owner makes
with `claude setup-token`. No catalogue entry, workflow or script exists for
it.

Facts from Claude's page (https://code.claude.com/docs/en/github-actions,
read 2026-12-14) that the design must answer:

- With no `github_token` input, the Action authenticates as the Claude
  GitHub App. A commit pushed with `GITHUB_TOKEN` starts no workflow, so
  CI would not run on the builder's push.
- The Action refuses an event whose actor is a bot, unless `allowed_bots`
  names it. On an issue event, the actor needs write access.
- The GitHub Actions coordinator writes its labels as
  `github-actions[bot]` with `GITHUB_TOKEN`, and those events start no
  workflow run (design section 14.5).
- Claude Code v2.1.347 changed the Claude Code GitHub Actions: a read-only
  Bash command with shell syntax, such as `$` or brackets, now needs the
  app's permission or a `Bash` allow rule (release notes of v2.1.347,
  https://github.com/anthropics/claude-code/releases/tag/v2.1.347, read
  2026-12-18). The same release says that a Bash allow rule no longer
  covers a command that `xargs` runs. The builder's allowed tools must
  let its usual read commands run.

Related: SF-CLAUDE-ACTION-REVIEWER-1 measures the same Action as a reviewer.
SF-CLOUD-BUILDER-1 is the Claude cloud builder in Anthropic's cloud, which
stays a choice.

## What it must prove

- The design first: section 7 names what notices the start record for this
  work type, and how the start of each coordinator reaches the workflow
  (the bot rule and the `GITHUB_TOKEN` rule above). Section 5, One identity
  for each role, names this builder's GitHub identity. The workflow reads
  the job only from the start record (section 7, The rules for every place).
- The sandbox run shows that read commands with shell syntax (a `$` or
  brackets) run in the builder, or the item names the allow rule that it adds
  for them (the v2.1.347 change above).
- A catalogue entry with `runsOn` `github-hosted-runner`, its limit, its
  time limit, its model, and its start, status and stop scripts or the
  reason that a place needs none. A schema change, if one is needed, bumps
  `schemaVersion` (check the other open branches first).
- A workflow template that the bootstrap writes. It pins the Action by its
  full commit SHA, and its `permissions:` are the narrowest that work. It
  never takes the job from text in a `${{ }}` inside a `run:` step.
- The builder uses `GITHUB_TOKEN` or the Claude GitHub App token, never a
  personal access token.
- The workflow runs on a GitHub-hosted runner of a public target. On a
  private target it runs only on a builder-only pool of single-use
  self-hosted runners that the owner chose and whose labels the settings
  file names (design section 7, host 2; SF-SETTINGS-BUILDER-RUNNER-1). It
  never runs on a runner that runs the target's CI, and never on a
  GitHub-hosted runner of a private target. A public target never gets a
  self-hosted runner.
- The builder writes its end record as the factory's builders do, and the
  coordinator reads it (Pester tests with mutation checks for each rule
  the code adds).
- A sandbox run in `factory-sandbox`: one job from Ready to a pushed branch
  with the builder, with nothing pressed. Its push starts CI, and `CI
  result` runs on the head commit. Record the time, the GitHub Actions
  minutes and the use of the plan.
- The README picture of the tools (`docs/images/readme/tools-*.svg`, and
  its alt text) shows the Claude cloud builder as the default Claude
  builder, and this builder as the second choice.
