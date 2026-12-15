# SF-RISKY-PC-ONLY-1: a risky job reaches a cloud builder when the registry gives risky-path to that builder

**DONE 2026-12-15.** PR: feat/sf-route-builder-host-1-cloud-builders-take-hard-jobs. Filed 2026-12-05 by SF-JOB-FACTS-1 (review round 1). Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-RISKY-PC-ONLY-1** | 2026-12-15. **A risky job goes only to a builder on the PC or in Anthropic's cloud, whatever the registry's canDo says** |

## What is wrong

Design section 7 (routing) sends a risky job to a PC builder, and the
SF-JOB-FACTS-1 decision says a risky job "never goes to a cloud builder".
The code does not hold that as a rule. `Select-SfWorkType`
(`src/SoftwareFactory/Private/registry/Select-SfWorkType.ps1`) adds the
need `risky-path` for a risky job, and takes the first usable builder whose
`canDo` holds it. The sample registry and the catalogue give `risky-path`
only to the PC builders, so today a risky job goes to the PC.

The registry is data that the owner changes. If an entry whose `runsOn` is
`github-hosted-runner` or `anthropic-cloud` gets `risky-path` in its
`canDo`, a risky job goes to that cloud builder. The setting `complexity`
does not stop it either: its places can allow the cloud. The builder of a
risky job then runs in the cloud, which the design rules out.

The guard does not close this gap. It asks for the security pass only when
a changed path matches a risky path of the settings file
(`Get-SfGuardDecision`, check 3). A job that only the decider made risky
(the label `risk:risky`) changes no risky path, so the guard asks for no
security pass. Such a job can then be built in the cloud and merged with a
review only.

## What it must prove

- The design first: section 7 says whether the rule holds whatever the
  registry and the settings say, and what the registry reader does with a
  cloud entry that lists `risky-path` (refuse it, or read it and never use
  it for a risky job).
- A Pester test: a registry whose cloud builder lists `risky-path`, with
  places that allow the cloud, and a risky job. The job goes to a PC
  builder, or waits for the owner when no PC builder is usable. It never
  gets the cloud builder's `worker:` label.
- A Pester test for each cloud place (`github-hosted-runner`,
  `anthropic-cloud`), and one for a `runsOn` that is `to-prove`.
- If the reader refuses such an entry: a test of the refusal reason, by
  name, and the app shows the registry as Not known with that reason.
- A mutation check: remove the rule, and the tests fail.

## Done (2026-12-15)

Built in the branch of SF-ROUTE-BUILDER-HOST-1, which needed the same rule.
The owner's decision of 2026-12-15 (choice A of SF-ROUTE-BUILDER-HOST-1)
changed the rule this item asked for: a risky job may now go to a builder in
Anthropic's cloud as well as on the PC, because probe 6 of
SF-ACTION-BUILDER-SANDBOX-1 showed that such a builder cannot change a rule
or read a secret. So this item is re-scoped from "PC only" to "the PC or
Anthropic's cloud".

- **The design.** Section 7, Which builder takes a risky job or a complex
  job: the rule holds whatever the registry and the settings say. The
  registry reader still reads an entry at another place that lists
  `risky-path`; routing never uses it for a risky job.
- **The code.** `Select-SfWorkType` keeps, for a risky job, only builders
  whose `runsOn` is in `Get-SfRiskyJobPlace` (`pc`, `anthropic-cloud`). The
  filter runs before the places of the setting `complexity`. With none left,
  the job waits for the owner, and the reason says where a risky job runs.
- **The guard's gap** that this item named is not changed here: a job that
  only the decider made risky changes no risky path, so the guard asks for
  no security pass. Such a job can now be built in Anthropic's cloud. Filed
  as SF-GUARD-RISK-LABEL-1.
- **Tests and mutations.** In `tests/unit/Registry.Tests.ps1` and
  `tests/unit/Route.Tests.ps1`: a builder that lists `risky-path` at each
  `runsOn` of the work-types schema (`github-hosted-runner`,
  `azure-functions`, `owner-session`, `to-prove`) never gets a risky job;
  with a PC builder on, the PC builder takes it; with none, the job waits for
  the owner with the exact reason. Mutations M1 to M4 of SF-ROUTE-BUILDER-HOST-1
  (filter removed, a runner added, Anthropic's cloud taken out, the owner flag
  off): each caught.