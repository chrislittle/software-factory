# SF-COPILOT-AGENT-START-TOKEN-PROBE-1: a sandbox probe says if a fine-grained token starts the Copilot cloud agent from a workflow

**OPEN.** Filed 2026-12-15 by SF-COPILOT-AGENT-START-NO-PC-1. Kind: probe, in the sandbox only. It needs the owner to make one token in the sandbox.

> **Open board** | Waiting on the owner | 20 | **SF-COPILOT-AGENT-START-TOKEN-PROBE-1** | **Make one fine-grained token for the sandbox, so a probe can show that a workflow starts the Copilot cloud agent with it** |

## What it is

The owner decided on 2026-12-15 that a factory workflow starts the Copilot
cloud agent with a fine-grained personal access token of the owner (design
section 7, How the Copilot cloud agent starts). SF-COPILOT-AGENT-START-NO-PC-1
built the workflow and the scripts. Nothing measured that the token works
from a workflow.

- GitHub's page says that the agent tasks API "only supports user-to-server
  tokens", and lists a personal access token as one
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
  read 2026-12-15).
- GitHub's REST page says that "Start a task" is "only available to users
  with a Copilot Business or Copilot Enterprise subscription"
  (https://docs.github.com/en/rest/agent-tasks/agent-tasks, read
  2026-12-15). The factory makes the assignment call, not that call. Whether
  the limit applies to it is not verified.

## The owner's part

Make one fine-grained personal access token:

1. Limit it to the sandbox repository only.
2. Give it read of metadata, and read and write of actions, contents,
   issues and pull requests.
3. Pick a short expiry date.
4. Keep it as the secret `FACTORY_COPILOT_START_TOKEN` of the GitHub Actions
   environment `factory-copilot-start` of the sandbox, which allows only the
   default branch (docs/owner-actions.md, action 17). Never as a repository
   secret.

## What it must prove

- The workflow `factory-copilot-start.yml` (from the template) on the
  sandbox's default branch, with `.factory/module/` and the scripts of
  `copilot-coding-agent`, gets HTTP 201 for the assignment, and the answer
  names the assignee `Copilot`. Record the run, the time, the HTTP status
  and the assignees.
- The Copilot cloud agent then opens a draft pull request, and GitHub
  records `copilot_work_started`. Record the account of the assignment
  event.
- The owner's Copilot plan, and whether the call worked on it: that says
  whether the Business or Enterprise limit applies. A refusal that names
  the plan is a fail, recorded with its words.
- A token with one permission fewer: which permission GitHub asks for in
  the refusal (the header `X-Accepted-GitHub-Permissions`).
- The risk of design section 7: can this token push to `main`, or pass a
  rule of `main` that the owner can bypass? Probe with a branch that is
  thrown away, and never merge.
- The check of who added the label (review round 1 of
  SF-COPILOT-AGENT-START-NO-PC-1): the sparse checkout of `.factory` gives
  the run `.factory/settings.json`, and `github.event.sender.login` is the
  account that added the label. Record it for the coordinator's label and
  for a label that another account adds by hand: that run must stay green,
  skip the step with the token, and start nothing.
- The environment keeps the token from another branch: a workflow pushed
  to a job branch that references `factory-copilot-start` gets no secret
  (record what GitHub does: the job waits, fails, or runs with an empty
  value). A workflow with no environment gets no secret either. A run on a
  tag named like the default branch is refused too. Record the readiness
  line Copilot start before and after the environment is made.
- The rights of the readiness reads (review of the security fix,
  SF-COPILOT-AGENT-START-NO-PC-1): with a sign-in that has fewer rights,
  record what GitHub answers (404 or 403) for the read of the repository
  secret and of the environment secret. The line Copilot start must never
  say Passed when a 404 comes from missing rights.
- Before the sandbox run, run `Test-SfFactoryReady` and record that the
  line Copilot start says Passed. The bootstrap does not write the
  workflow yet, so the sandbox gets it by hand.
- An expired or missing token: the run is red, and its log has the line
  about HTTP 401 or the missing secret. Remove the secret for one run to
  measure it.
- What the probe used: GitHub Actions minutes, and Copilot credits.
- A probe that could not run is Not known, never a fail.
- Cleanup: the token revoked, the secret removed, the issues and pull
  requests closed.
