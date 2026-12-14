# SF-ACTION-BUILDER-SANDBOX-1: a sandbox probe says whether a builder on a runner, or in Anthropic's cloud, can change a setting, a rule or a secret

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: probe in the sandbox.

> **Open board** | Stage 1: pieces | 23 | **SF-ACTION-BUILDER-SANDBOX-1** | **Nobody has measured that a builder on a runner, or in Anthropic's cloud, cannot change the target's settings, rules or secrets, and the merge GitHub App waits for that** |

## What it is

Design section 7, Where builders run by default, says that a builder on a
runner uses `GITHUB_TOKEN` or the Claude GitHub App's token. The Claude
GitHub App asks for Administration, read, and for no Secrets and no
Environments permission (https://code.claude.com/docs/en/github-actions,
read 2026-12-14). A change to a ruleset needs Administration, write
(design section 5, The worker's token on the PC, Measured). So by the
documentation such a builder cannot change a rule. That is NOT measured.

Three facts make the probe needed:

- The same App asks for Actions, write, Workflows, write, and Repository
  hooks, write. A builder can push a workflow of its own.
- "Any user with write access to a repository can read every secret of
  that repository" (design section 14.5). The builder holds
  `CLAUDE_CODE_OAUTH_TOKEN` in its own job.
- A deleted secret's credential "stays valid" (the same Claude page).

The Claude cloud builder in Anthropic's cloud (host 3) is in this item too.
Claude's page says that GitHub credentials never go into the session's sandbox,
and that GitHub applies the branch rules "to the GitHub access you
connected" (https://code.claude.com/docs/en/security, read 2026-12-14). So
the session acts with the owner's connected access through the Claude
GitHub App. Whether that can change a setting, a rule or a secret is not
measured.

docs/owner-actions.md, action 14, waits for this probe on a target where
no PC work type of any role is on and a Claude builder is on.

## What it must prove

Each probe runs in `factory-sandbox` (and in `factory-sandbox-public` where
rules need a public repository), with the builder's own token, on a job
made for the probe. Nothing starts, re-runs or cancels a run by hand.

- Probe 1: a new ruleset, a change to a ruleset, and its delete. Record the
  HTTP status and the header `X-Accepted-GitHub-Permissions`.
- Probe 2: a new environment, a change to its deployment branch rule and to
  its admin bypass.
- Probe 3: a read of the list of secrets and of a secret's public key; a
  write of a secret.
- Probe 4: a change to the repository settings and the Actions settings;
  a new webhook (Repository hooks).
- Probe 5: a workflow that the builder pushes on its job branch. Record
  which secrets that run gets, and whether it gets an environment secret
  of an environment with a branch rule.
- Probe 6: probes 1 to 4 again from a session of the Claude cloud builder
  in Anthropic's cloud. Record the account and the GitHub App of each call.
- For each probe: passed, failed or Not known, with the run and the time. A
  probe that could not run is Not known, never a fail.
- The results in `docs/design.md` section 7 (Where builders run by default)
  and section 5 (The merge identity), with the date. If a call is not
  refused, the probe removes what it made, and the decision goes back to
  the owner.
