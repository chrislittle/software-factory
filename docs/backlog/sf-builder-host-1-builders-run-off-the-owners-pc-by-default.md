# SF-BUILDER-HOST-1: builders run off the owner's PC by default, on a host that each target chooses, and the PC runs only the app

**DONE 2026-12-14.** PR: docs/sf-builder-host-1-github-default. Filed 2026-12-14 from the owner's decision of that day. Kind: design (documents only).

> **Open board** | Closed since this list was last checked | 1 | **SF-BUILDER-HOST-1** | 2026-12-14. **The design now says that no builder runs on the owner's PC by default: each target chooses a GitHub-hosted runner, a builder-only runner pool of the owner or Anthropic's cloud, no builder runs on a CI runner, and a PC builder is a choice the owner turns on** |

## What it is

The owner decided on 2026-12-14:

- The goal: no worker of any role runs on the owner's PC by default, and
  the PC runs only the app. No builder runs on the PC by default. Today the
  catalogue still sets the Claude reviewer and the Claude security reviewer
  on the PC (SF-REVIEWERS-OFF-PC-1), so the goal is not met yet.
- The host of a builder is a choice for each target, of three. None uses
  the owner's own sign-in on the PC:
  1. a GitHub-hosted runner, the default of the Copilot cloud agent on a
     public target (free there);
  2. a builder-only pool of the owner's ephemeral single-use self-hosted
     runners (Ubuntu x64), which never runs CI (private targets only). A
     small starter makes one fresh machine for each job, and its credential
     stays in Azure Key Vault. A Claude builder uses the pool only when the
     owner chooses it;
  3. Anthropic's cloud: the Claude cloud builder, on the owner's Claude
     plan, with no GitHub Actions minutes. It is the default Claude builder
     of every target, public or private.
- A builder never runs on a runner that runs the target's CI. Building and
  CI stay apart.
- A private target never depends on included GitHub Actions minutes,
  because other automation of the owner already uses them. There the
  Copilot cloud agent runs on the builder-only pool.
- The Copilot cloud agent's custom environment was considered and
  rejected: its machine runs all the time, its host is a prerelease, and
  it holds a Copilot sign-in.
- The second choice of Claude builder is Claude Code in a GitHub Actions
  job (the Claude Code GitHub Action) on a runner. It signs in with the
  owner's plan key: the owner runs `claude setup-token` once and stores the
  result as the repository secret `CLAUDE_CODE_OAUTH_TOKEN`.
- For an owner with only GitHub Copilot, the builder is the Copilot cloud
  agent.
- A PC work type is a fourth choice that the owner turns on, with a plain
  warning that it runs with the owner's own GitHub sign-in and rights.
- The switch of `gh` on the PC to a fine-grained token (design section 5,
  The worker's token on the PC; docs/owner-actions.md, action 15) is no
  longer a step for every owner. A `gh` sign-in is for the whole PC, so the
  switch changes every other project of the owner. A normal owner must
  never have to change his own sign-ins.

The second and third hosts, the rule that a builder never runs on a CI
runner, and the rule on included minutes came the same day, in that order.

## What it must prove

- `docs/design.md` says the decision, with a source and a date for each
  fact about GitHub and Claude, and every sibling document agrees with it.
- Each part that is not built is its own OPEN item with its board line.
- The full suite passes, with the ledger, the words and the no-live-identifier
  gates.

## Done (2026-12-14)

**What changed** (documents only; no code, no schema):

- `docs/design.md`:
  - the status line at the top;
  - design rule 2: no builder on the PC by default, the three hosts, the
    PC builder as a fourth choice after a warning; the decision of
    2026-11-30 stays for that choice;
  - design rule 3: the Claude Code GitHub Action builder may run on a
    GitHub-hosted runner; a builder never runs on a runner that runs the
    target's CI; a builder of a private target may run on a builder-only
    machine of the owner;
  - section 3a: the builders row, and the Claude Code GitHub Action in New
    Claude features and its table row;
  - section 5, The worker's token on the PC only: a dated block that says
    the step was withdrawn for every owner and why, and that the decision of
    2026-12-11 stays for an owner who turns a PC builder on; the Not done
    and What stays open lines;
  - section 5, Where it runs, Rejected as coordinator: the Action stays a
    choice for a worker;
  - section 7: the work type table, the routing text (with the defaults, a
    risky job and a complex job wait), the path table, the new subsection
    Where builders run by default (the decision, the three hosts with when
    each is the default and what each costs, the builder-only runner pool
    and its starter, the custom environment as considered and rejected, the identity in Anthropic's cloud, why with sources, the token
    on a runner, what the builder can change, what the Action needs, and
    what is not built), How a worker starts (the owner's decisions list,
    the Copilot start, the place table, The owner's PC, A GitHub-hosted
    runner);
  - section 10, stage 1: the probes of the new builder hosts;
  - section 12: a new row for this decision, the Copilot start row, and a
    new not-decided row for routing;
  - section 13: step 3 (PC work types off by default), the Your actions
    step of action 14 (its wait now depends on a PC builder), a new step
    for the secret `CLAUDE_CODE_OAUTH_TOKEN`, and the readiness line Worker
    admin rights (only when a PC builder is on; not built).
- `docs/owner-actions.md`: action 14 (the wait for a target with no PC
  builder) and action 15 (only for a PC builder, with the dated history).
- `docs/user-guide.md`: Compute, the risky label step, and the line Worker
  admin rights.
- `docs/agent-guide.md`: the line of the worker admin rights, and What you
  cannot do yet.
- `README.md`: Supported tools (the hosts of a builder) and what the work
  costs.
- Items changed: SF-WORKER-OS-ACCOUNT-1 and SF-WORKER-ADMIN-TOKEN-1 (only
  for a PC builder now), SF-COPILOT-AGENT-START-PROBE-1 (no longer
  optional), SF-CLOUD-BUILDER-1 (host 3) and SF-CLAUDE-ACTION-REVIEWER-1
  (a link).

**Sources, each read 2026-12-14:**
https://code.claude.com/docs/en/github-actions,
https://code.claude.com/docs/en/security,
https://github.com/anthropics/claude-code-action/blob/main/docs/security.md,
https://docs.github.com/en/actions/concepts/security/github_token,
https://docs.github.com/en/actions/reference/security/secure-use,
https://docs.github.com/en/copilot/concepts/agents/coding-agent/risks-and-mitigations,
https://docs.renovatebot.com/security-and-permissions/,
https://docs.github.com/en/billing/concepts/product-billing/github-actions,
https://docs.github.com/en/copilot/concepts/billing/copilot-requests,
https://docs.github.com/en/copilot/concepts/agents/coding-agent/about-coding-agent,
https://docs.github.com/en/copilot/how-tos/use-copilot-agents/coding-agent/customize-the-agent-environment,
https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/customize-cloud-agent/create-a-custom-environment,
https://docs.github.com/en/actions/concepts/runners/github-hosted-runners.

**Found on the way:**

- The Copilot risks page does not say where the agent runs; the design
  uses the measurement of SF-COPILOT-AGENT-1 for that. The Renovate page
  does not say that its tokens are short-lived. No Dependabot page was
  read, so the design says "not verified" for Dependabot.
- A push with `GITHUB_TOKEN` starts no CI run, and the Action refuses an
  event from a bot unless `allowed_bots` names it. The GitHub Actions
  coordinator writes as `github-actions[bot]` with `GITHUB_TOKEN`. Both go
  to SF-ACTION-BUILDER-1.
- The Claude GitHub App asks for Workflows, write, Actions, write and
  Repository hooks, write. A builder holds the plan key in its own job.
  Both go to SF-ACTION-BUILDER-SANDBOX-1.
- A cloud session in Anthropic's cloud keeps the GitHub credential off its
  sandbox, but it acts with the owner's connected GitHub access, and "A rule
  that access can bypass doesn't block a session's push". The probe of
  SF-ACTION-BUILDER-SANDBOX-1 covers that identity too.
- Design rule 3 said that the target's own CI runners run only CI. The
  owner kept that: a builder never runs on a CI runner, and host 2 is a
  builder-only runner pool.
- SF-COPILOT-RUNNER-PROBE-1 measured two runs on 2026-12-14: no billable
  minutes, the commits carry the owner's GitHub user with Copilot as
  co-author, and each runner removed itself. In run 2 the sandbox CI also
  failed on the one test that the agent reported as failed. Which
  registration method gives a single-use runner, and that no sign-in stays
  on the machine, are Not known, and the design says so.
- The FactoryWords gate refused a short form of the word for a machine
  that Claude's security page uses, and a word for buyers in a quote of
  GitHub's page. The design now gives those facts in its own words.
- The routing defaults send a risky job and a complex job only to a PC
  builder. With no PC builder on, they wait. Filed as
  SF-ROUTE-BUILDER-HOST-1, an owner decision.
- Design section 5, One identity for each role, still says that the
  builder's identity is the owner's login. Another open branch edits
  section 5, so this branch did not change it. SF-ACTION-BUILDER-1 holds
  it.
- The README picture of the tools still shows Claude Code on the PC as the
  Claude builder. SF-ACTION-BUILDER-1 holds it.

**Tests and mutation checks.** No code changed, so no new test. 0 applied,
0 caught. The full suite ran once at the end (the gates of the ledger, the
words, the links and the identifiers).

**New items** (each OPEN, with its board line):

- SF-ACTION-BUILDER-1: the Claude Code GitHub Action builder work type.
- SF-ACTION-BUILDER-SANDBOX-1: the probe that a builder on a runner, or in
  Anthropic's cloud, cannot change a setting, a rule or a secret.
- SF-SETTINGS-BUILDER-RUNNER-1: the settings field for the labels of the
  owner's builder-only runner pool, which refuses a CI runner label.
- SF-SELF-HOSTED-BUILDER-SANDBOX-1: a sandbox run of the builder on a
  builder-only single-use runner that holds no credential of the owner.
- SF-WORKER-ADMIN-PC-ONLY-1: the readiness line Worker admin rights only
  when a PC builder is on.
- SF-COPILOT-AGENT-START-NO-PC-1: a start of the Copilot cloud agent that
  needs no PC.
- SF-BOOTSTRAP-PLAN-KEY-1: the bootstrap sets the PC builders off, offers
  the hosts, warns, and asks for the plan key secret.
- SF-ROUTE-BUILDER-HOST-1: the owner decides which builder takes a risky or
  complex job when no PC builder is on.
- SF-COPILOT-RUNNER-PROBE-1: a sandbox run of a Copilot cloud agent job
  on one ephemeral runner labelled for builders. It measures the billable
  minutes, the push identity, that the runner removes itself and the
  machine is deleted, and that no sign-in is left. Two earlier versions of
  this probe in this branch were never merged: one for a self-hosted runner
  of any kind, and one for the custom environment that the owner rejected.
- SF-BUILDER-RUNNER-STARTER-1: the starter that makes one fresh machine for
  each job of the pool, with its credential in Azure Key Vault.
- SF-BUILDER-SETUP-FROM-CI-1: the install writes the builder setup and the
  setup script of the Claude cloud environment from the target's CI files,
  and proves it with one trial job.
- SF-ITEM-FILING-CAP-1: the owner caps how many new items agents file, and
  the factory tells a defect from a note.

**Measured results of the same day.** The owner ran
SF-COPILOT-RUNNER-PROBE-1 twice in `factory-sandbox` on 2026-12-14. Two
Copilot cloud agent jobs ran on single-use Ubuntu 24.04 runners labelled
for builders, with no billable minutes in the run timing, and each runner
removed itself. In the first run the agent could not run the tests,
because the machine had no `pwsh`. The item holds the table, and design
section 7 cites it.

**The third direction of the day.** The owner directed that Claude
builders and GitHub Copilot builders run at the same time, each within its
own plan's limit, because one plan's allowance is not enough for a large
backlog. Section 7 says it (The Claude path and the GitHub Copilot path,
Both paths run at the same time; Where builders run by default, The GitHub
Copilot path), with the three things that are open for the Copilot cloud
agent on a private target. SF-ROUTE-PATHS-1,
SF-TOOL-PARITY-1 and SF-COPILOT-AGENT-1 have a dated note.

**Review round 1 (2026-12-14).** The independent review said FIX FIRST.
The coordinator made the owner's decisions A and B. What was done:

- A. The goal is that no worker of any role runs on the PC by default; the
  catalogue still sets the Claude reviewer and the Claude security reviewer
  on the PC. Design rule 2 now states the goal and the fact apart. Every
  relaxation (Your actions 14 and 15, the line Worker admin rights,
  SF-WORKER-OS-ACCOUNT-1, SF-WORKER-ADMIN-TOKEN-1,
  SF-WORKER-ADMIN-PC-ONLY-1, SF-BOOTSTRAP-PLAN-KEY-1) is keyed on "no PC
  work type of any role is on". The agent guide lines of actions 14 and 15
  say the same. New item: SF-REVIEWERS-OFF-PC-1, with every entry that has
  `runsOn` `pc` and `on` true.
- B. The default Claude builder of every target is the Claude cloud
  builder in Anthropic's cloud. The Claude Code GitHub Action builder is the
  second choice: the host table, the work type table, section 3a, section
  10, section 12, the README, the agent guide and SF-BOOTSTRAP-PLAN-KEY-1.
- C. The joined rows of the GitHub Copilot CLI builder and the Copilot
  cloud agent in the work type table are two rows. The agent row names a
  GitHub-hosted runner for a public target and the builder-only pool for a
  private one.
- D. Every place agrees with the Results table of
  SF-COPILOT-RUNNER-PROBE-1, with run 2's CI: Lint passed, and the Pester
  tests and `CI result` failed on the one test that the agent reported.
- E. The identity column of host 1 and host 2 says that the Copilot cloud
  agent's pull request and commits carry the owner's GitHub user. Action 14
  waits for the Copilot proof too, for a target whose builder is the
  Copilot cloud agent; SF-COPILOT-RUNNER-PROBE-1 now asks for that proof.
- F. "With no paid minutes" is gone as a narrowing; "single-use" replaces
  "one-job"; the agent guide has no phrasal verb in the changed lines; the
  quote "stays valid" names its page.

No code changed, so no test and no mutation (0 applied, 0 caught). The full
suite ran once after the fixes.