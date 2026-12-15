# SF-COPILOT-AGENT-START-NO-PC-1: the Copilot cloud agent starts with no PC

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: design and code, after a probe. Built 2026-12-15 on branch `feat/sf-copilot-agent-start-no-pc-1-cloud-start`; it stays open until the token probe passes and the sandbox runs with both coordinators are done.

> **Open board** | Stage 1: pieces | 24 | **SF-COPILOT-AGENT-START-NO-PC-1** | **A factory workflow starts the Copilot cloud agent with the owner's token; the token probe and two sandbox runs are left** |

## What is wrong

The owner decided on 2026-12-14 that the owner's PC runs only the app by
default (design section 7, Where builders run by default). For an owner
with only GitHub Copilot, the default builder is the Copilot cloud agent.

Until this item, the command on the PC made the call that starts it, with
`gh` as the owner (SF-COPILOT-AGENT-START-DECISION-1, choice A). So that
builder started only at a run of the PC's task. GitHub's page says the call
needs a user token
(https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
read 2026-11-30). Design section 14.5 says an installation token does not
work.

## Measured on 2026-12-15 (SF-COPILOT-AGENT-START-PROBE-1)

A Claude cloud scheduled task started the Copilot cloud agent with one REST
call (HTTP 201), and the agent worked the issue. A workflow's `GITHUB_TOKEN`
was refused (HTTP 403), with `issues: write` and `pull-requests: write`.

## The owner's decision of 2026-12-15

The owner first left the choice to the maintainer, and then rejected a
Claude part in the GitHub Copilot path. The decision, in design section 7
(How the Copilot cloud agent starts) and section 12:

- One way to start the Copilot cloud agent, for every owner, inside GitHub.
  The coordinator adds the label `start:copilot-cloud-agent` to the job
  ticket after the start record. A factory workflow of the target, on
  `issues: labeled`, makes the start call.
- The workflow uses a fine-grained personal access token that the owner
  makes. It is for the target repository only, with the permissions of
  GitHub's page: read of metadata, and read and write of actions, contents,
  issues and pull requests
  (https://docs.github.com/en/copilot/how-tos/use-copilot-agents/cloud-agent/use-cloud-agent-via-the-api,
  read 2026-12-15). It is the GitHub Actions secret
  `FACTORY_COPILOT_START_TOKEN`. The owner picks its expiry date, and the
  factory warns before it expires. (Changed by the security pass of review
  round 1: the secret lives in the environment `factory-copilot-start`,
  never in the repository. See below.)
- The reasons: one path for each lane (the Copilot lane stays in GitHub,
  the Claude lane in Anthropic's cloud); one way to build and test, not
  two; a token for one repository is narrower than Claude's connected
  GitHub access, which reaches every repository that the owner granted.
- The PC start (choice A) stays only as an opt-in for PC builders.
- A start from a Claude cloud scheduled task (proven by the probe) is not
  built: the owner rejected it because it mixes the two paths.
- Not proven: the token from a workflow, and whether the limit of the REST
  page ("only available to users with a Copilot Business or Copilot
  Enterprise subscription", https://docs.github.com/en/rest/agent-tasks/agent-tasks,
  read 2026-12-15) applies to the assignment call
  (SF-COPILOT-AGENT-START-TOKEN-PROBE-1).

## What it must prove

- The design first: section 7 names the part that makes the call with no
  PC, and the token it uses. Done (How the Copilot cloud agent starts).
- The start, status and stop scripts of the Copilot cloud agent run there,
  with Pester tests and a mutation check for each rule. Done (below).
- The token probe passes (SF-COPILOT-AGENT-START-TOKEN-PROBE-1). Left.
- A sandbox run: one job at Ready starts the Copilot cloud agent with the
  owner's PC off, through the label, the workflow and the token. Left: it
  needs the owner's token in the sandbox, and the workflow and the scripts
  on the sandbox's default branch. The session runs it.
- The owner's decision is one way for every owner, and an owner with only
  GitHub Copilot has the GitHub Actions coordinator. So the item stays
  OPEN until a sandbox run with the GitHub Actions coordinator passes too
  (SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1). A run with the cloud
  scheduled task coordinator alone does not close it.

## Built so far (2026-12-15)

The design changed first: section 7 (The GitHub Copilot path, open point 3;
What is not built; The owner's decisions of 2026-11-30; the table Each
place; A GitHub-hosted runner; the new block How the Copilot cloud agent
starts) and the section 12 row "What makes the call that starts the Copilot
cloud agent".

**What is built:**

- The label. `Get-SfWorkerStartLabel` gives `start:copilot-cloud-agent` for
  the builder of the Copilot cloud agent, and nothing for its other kinds.
  `Test-SfCopilotAgentWorkType` says which entry that is: `runsOn`
  `github-hosted-runner` and `needs` `copilot-coding-agent`. Copilot code
  review and the GitHub Actions coordinator are not it. The coordinator's
  order (remove an old label, post the start record, add the label) and the
  repair (`Get-SfStartLabelRepair`) work for it with no change.
- The rules of the run, once for two places. The body of
  `Invoke-SfCloudWorkerStart` moved to the private
  `Invoke-SfWorkerStartOnEvent`, with `-Place` `anthropic-cloud` or
  `copilot-workflow`. `Get-SfCloudWorkerStartDecision` takes `-Place`: in
  the Copilot place it starts only the Copilot cloud agent.
- The command `Invoke-SfCopilotAgentStart` (exported): the start record by
  its author, the end record, the pause, one claim, the end record with
  `failed` after `refused` or `failed`. It runs the start script of the
  default branch with `SF_MODULE_PATH` set to its own module.
- The command `Invoke-SfCopilotAgentScript` (exported), which the three
  templates call. Start: `refused` for another work type or kind; else the
  one call, read by `Get-SfCopilotAgentAssignResult`: `started` only when
  GitHub's answer names the assignee `Copilot`; a 4xx is `failed`; no
  answer, a 5xx or a 2xx that cannot be read is Not known. A call that
  throws is Not known. Status answers `not-known`; stop answers `failed`.
- The boundary call `Add-SfCopilotAgentAssignee`: one POST of
  `copilot-swe-agent[bot]` through `Invoke-SfGitHubCall`, made once.
- The templates `Templates/bootstrap/work-types/copilot-coding-agent/`
  (start, status, stop).
- The workflow template `Templates/bootstrap/factory-copilot-start.yml` and
  `Get-SfCopilotStartWorkflowText`, which fills in the label. The job runs
  only for the factory's label; `permissions: contents: read`; the secret
  only in the env of the one step that runs the command; the checkout keeps
  no credential; the action is pinned by its commit SHA; the issue number
  reaches the command only through an environment variable; one run at a
  time for each job ticket, never cancelled.
- No schema changed. The expiry date is not in the settings file: another
  branch takes target-settings v9, so the warning is its own item
  (SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1).

**Tests.** `tests/unit/CopilotAgentStart.Tests.ps1` (59 tests: the work
type and its label, the repair, the answer of the call, the call itself,
the script command, the start command with a model of GitHub, a kill-resume
test at each write, the three templates run for real in a child pwsh against
a stub module, and the workflow template). `tests/unit/Coordinator.Tests.ps1`
(1 new test: the coordinator writes `start:copilot-cloud-agent` after the
start record). The tests of the Claude cloud start still pass after the move
of its body (`CloudWorkerStart.Tests.ps1`, 104).

**Mutation checks: 30 applied, 30 caught.** Each against
`CopilotAgentStart.Tests.ps1`, restored after, with a clean `git status`:

- the work type: no `needs` term; no `runsOn` term;
- the answer: every 2xx is `started`; the login compared with no case; a
  4xx is Not known; no answer is `failed`; a 5xx is `failed`; an answer that
  cannot be read is `started`;
- the script: no work type check; no kind check; a throw is `failed`; an
  input it refuses exits 0;
- the label: for every kind of the agent; no Copilot branch; another label;
- the decision: no place check; the command with the place of the cloud;
  no `SF_MODULE_PATH`; the environment not passed to the script;
- the call: another assignee; another path;
- the workflow: `issues: write`; `cancel-in-progress: true`;
  `persist-credentials: true`; the issue number in the `run:` text; one more
  event; the secret in the job's env;
- the templates: start calls status; stop of another work type; a failed
  import exits 0.

**New items filed:**

- SF-COPILOT-AGENT-START-TOKEN-PROBE-1: the sandbox probe of the token.
- SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1: the warning before the token
  expires.
- SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1: a label of the GitHub
  Actions coordinator starts no workflow run.
- SF-COPILOT-AGENT-START-PRIVATE-MINUTES-1: the workflow uses included
  GitHub Actions minutes on a private target.
- SF-COPILOT-AGENT-START-BOOTSTRAP-1: the bootstrap writes the workflow and
  asks the owner for the token and the secret.

## Review round 1 (2026-12-15)

The independent review found 2 MUST FIX and 4 notes. Each is fixed in this
branch:

1. **Design section 3a did not say that the Copilot-only owner's builder
   does not start.** The GitHub Actions coordinator writes the label with
   `GITHUB_TOKEN`, and that starts no run. Fixed: section 3a says it, and
   points at SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1. "What it must
   prove" above now needs a sandbox run with the GitHub Actions coordinator
   too. ACTIONS-COORDINATOR-1 records the candidate way (`workflow_dispatch`
   to this workflow, which needs `actions: write` or a probe; not verified).
2. **An expired or missing token gave a green run that said nothing.**
   Fixed: the step ends with exit code 1 when the start failed or is Not
   known (`Outcome`, `ExitCode`). A run with nothing to start stays green.
   A Not known start still writes no end record. When GitHub answered a call
   of the run with HTTP 401, the log says that the token can be expired or
   missing. With no `GH_TOKEN`, the run makes no call and is red. The log
   never holds the token. SF-COPILOT-AGENT-START-TOKEN-EXPIRY-1 now says
   this true behaviour.
3. **Round 2: an answer that names Copilot is no proof of a new start
   while Copilot is an assignee already.** Fixed: the start script reads the
   assignees first. While `Copilot` is an assignee, or when the read fails,
   it answers Not known and makes no call. A remove-then-add is not proven
   safe, so the factory does not do it. The design says so, and
   SF-WORKER-START-GITHUB-1 now holds the round 2 start.
4. **The help of `Get-SfWorkerStartLabel` and `Get-SfStartLabelRepair`
   named only Anthropic's cloud.** Fixed: both name the label of the
   Copilot cloud agent.
5. **A label from an account with the triage role loaded the secret into a
   run.** Fixed: the first step has no token. It runs
   `Test-SfCopilotStartSender` on the settings file of the checkout (the
   sparse checkout is now `.factory`). Only an owner or the login of a
   coordinator source writes `allowed=true`, and only then does the step
   with the token run. Another account gets a green run. No settings file
   or no sender is a red run. That `github.event.sender.login` is the
   account that added the label is not verified from GitHub's page:
   SF-COPILOT-AGENT-START-TOKEN-PROBE-1 now measures it.
6. **`Invoke-SfCloudWorkerStart.ps1` had no final newline.** Fixed.

**Tests:** 30 more in `CopilotAgentStart.Tests.ps1` (89 in all): the exit
code of each outcome, the 401 line at the settings read, the claim post and
the start script answer, the missing and the blank token, the assignee read
(Copilot assigned, another login, a failed read, no list), the sender check
(owner, coordinator, triage, reviewer source, login case, no sender, no
settings file, a settings file that is not valid), and the workflow (the
sender step with no token, the `if` of the step with the token, both exit
codes, the checkout of `.factory`).

**Mutation checks: 33 applied, 32 caught, 1 equivalent.** Each against
`CopilotAgentStart.Tests.ps1`, restored after, with a clean `git status`:

- the exit code: `failed` green; `not-known` green;
- the outcome: a reason that starts "Not known" read as nothing; a start
  script path that is not a `.ps1` file read as nothing; refused or failed
  read as nothing; an answer that cannot be read read as nothing
  (EQUIVALENT: `ConvertFrom-SfWorkerScriptResult` starts each such reason
  with "Not known:", so the default gives `not-known` too);
- HTTP 401: the note never sets; not noted at the settings read; not noted
  at the claim post; the reason of the start script not read; no line in
  the report; not passed to the report;
- the token: no check of `GH_TOKEN`; a blank token passes;
- the assignees: a call while Copilot is assigned; a call after a failed
  read; the login compared with no case; no list read as no assignee; the
  read of another issue;
- the sender: an owner refused; the coordinator refused; any kind of source
  allowed; the login compared with no case; no check of an empty sender; a
  refusal is red; no settings file is green; the settings not passed to the
  rule;
- the workflow: the step with the token has no `if`; its exit code dropped;
  the sender step gets the secret; `allowed=true` always written; no
  settings file in the checkout; the exit code of the check dropped.

PSScriptAnalyzer named the first parameter name of the sender check an automatic variable, so the parameter is `-Login`. The 8 sender mutations ran again on the renamed code: 8 caught. Full suite after a merge of `origin/main`: 5075 passed, 0 failed, 1 skipped; node tests 10 files passed.

## Security pass of review round 1 (2026-12-15)

**The finding (MUST FIX, Medium):** the owner's token was a repository
secret. Any account with write access can read a repository secret (design
section 14.5). A model worker can push a workflow to its own branch (the
Claude builders through the App's Workflows write; the Copilot cloud agent
with no approval of its runs). With the token it could act as the owner:
post the owner's signals, and merge where the owner can bypass a rule. That
is a merge outside the guard.

**What changed:**

- The workflow has two jobs. The job `check` has no environment and no
  token. The job `start` needs it, runs only when it says `allowed=true`,
  and references the environment `factory-copilot-start`. Only that job
  names the secret.
- `Get-SfCopilotStartEnvironmentState` (boundary) reads the environment,
  its branch rules, its secret and a repository secret of the same name.
  `Get-SfCopilotStartEnvironmentDecision` says ready only when the
  environment allows one rule, the default branch, of the type branch,
  holds the secret, and no repository secret has that name. A failed read
  is not-known, never ready.
- The readiness line Copilot start (after Merge identity) says Passed,
  Missing with each reason, or Not known. It names the limit of a private
  target on GitHub Free. The factory knows the plan only through the
  environment: an environment with that rule shows that the plan has one.
  `Read-SfBootstrapTarget` now gives the repository's `private` field.
- `Test-SfCopilotStartWorkflowAllowed` is the gate that the bootstrap must
  use (SF-COPILOT-AGENT-START-BOOTSTRAP-1). The bootstrap does not write
  the workflow today; a test fails if any code takes the workflow text
  without the gate.
- Design sections 3a, 7, 12 and 13, docs/owner-actions.md action 17, the
  agent guide's table, TOKEN-PROBE-1 (it measures that a workflow on a job
  branch gets no secret) and BOOTSTRAP-1 say it.

**Tests:** `CopilotStartEnvironment.Tests.ps1` (new, 35), and 2 rewritten
template tests in `CopilotAgentStart.Tests.ps1`. The counts of
`FactoryReady.Tests.ps1` and `ReadmeQuickStart.Tests.ps1` now hold the new
line.

**Mutation checks: 22 applied, 22 caught** (S6 survived at first; a test
for both flags true was added, and it is caught now): the job `start` with
no environment; the job `check` with the secret; the job `start` with no
`if`; no environment read as not-known; every branch allowed; protected
branches ignored; more than one rule; the rule name with no case; a tag
rule; a second page ignored; no secret in the environment; a repository
secret; a failed read read as ready; not-known before missing; the private
words when not known; the gate open for not-known; the on flag ignored;
the read when the agent is off; no line; `private` not passed; the rules
read for every environment; no repository secret read.

Full suite after a merge of `origin/main`: 5111 passed, 0 failed, 1 skipped; node tests 10 files passed.
