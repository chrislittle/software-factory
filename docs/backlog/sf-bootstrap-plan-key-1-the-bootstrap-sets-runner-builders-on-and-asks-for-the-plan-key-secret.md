# SF-BOOTSTRAP-PLAN-KEY-1: the bootstrap sets the PC builders off by default, warns before one is on, and asks the owner for the plan key secret

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: code (bootstrap and catalogue).

> **Open board** | Open work | 123 | **SF-BOOTSTRAP-PLAN-KEY-1** | **The bootstrap shows no warning before the owner sets a PC builder on, and does not ask the owner to store the Claude plan key as a secret** |

## What is wrong

The owner decided on 2026-12-14 (design section 7, Where builders run by
default; section 13):

- each PC work type is off by default;
- the owner turns one on only after a plain warning: a PC worker runs with
  the owner's own GitHub sign-in and rights;
- for an owner with Claude, the default builder of every target is the
  Claude cloud builder in Anthropic's cloud. The second choice is the
  Claude Code GitHub Action builder. It needs the repository secret
  `CLAUDE_CODE_OAUTH_TOKEN`, which the owner makes with `claude setup-token`.

The bootstrap's catalogue
(`src/SoftwareFactory/Templates/bootstrap/work-types.catalog.json`) still
sets its PC builders on. The bootstrap shows no warning, and its Your
actions has no step for the secret.

## What it must prove

- The plan chooses the builder host by the rules of design section 7, Where
  builders run by default: the Claude builder runs in Anthropic's cloud for
  every target. The Copilot cloud agent runs on a GitHub-hosted runner for
  a public target. A private target never depends on included GitHub
  Actions minutes: there the Copilot cloud agent
  runs on the owner's builder-only pool of ephemeral single-use
  self-hosted runners (SF-COPILOT-RUNNER-PROBE-1,
  SF-BUILDER-RUNNER-STARTER-1). The plan asks the owner for the pool's
  labels (SF-SETTINGS-BUILDER-RUNNER-1). A Claude builder uses the pool
  only when the owner names it with a parameter. The plan never puts a builder on
  a runner that runs the target's CI, never puts a builder of a private
  target on a GitHub-hosted runner, and never chooses a self-hosted runner
  for a public target.
- With each `-Tools` choice, a plan of the bootstrap has no PC builder on,
  and no PC reviewer once SF-REVIEWERS-OFF-PC-1 is done (no PC work type of
  any role on),
  unless the owner turns it on with a parameter of the command (never a
  keyboard prompt, hard rule 6).
- A plan that turns a PC work type on prints the warning, in one plain
  sentence, before that line.
- With `-Tools claude` or `both`, and the Claude Code GitHub Action builder
  on (SF-ACTION-BUILDER-1), Your actions has the step: run
  `claude setup-token` once, and store the result as the repository secret
  `CLAUDE_CODE_OAUTH_TOKEN`. The bootstrap never reads, prints or writes
  the value.
- The readiness check reads whether that secret exists, by name only
  (the REST interface never returns a secret's value). The read is in the
  boundary folder.
- The routing of a job with the new defaults: the job reasons stay true
  (SF-ROUTE-BUILDER-HOST-1 holds the routing decision).
- The samples, the demo data of the app (`tools/Update-SfAppDemo.ps1`) and
  each test that reads the catalogue. A schema change, if one is needed,
  bumps `schemaVersion`.
- Pester tests and a mutation check for each rule. The README, the user
  guide and the agent guide say the new steps.

## Note from SF-WORKTYPE-STARTER-SET-1 (2026-12-16)

The catalogue now sets no PC builder on: a new install gets the starter
set (design section 7, The starter set). The samples in `schemas/samples/`
still have PC builders on. The warning before the owner sets a PC builder
on, and the step for the secret `CLAUDE_CODE_OAUTH_TOKEN`, are still not
built.
