# SF-RISKY-PC-ONLY-1: a risky job reaches a cloud builder when the registry gives risky-path to that builder

**OPEN.** Filed 2026-12-05 by SF-JOB-FACTS-1 (review round 1). Kind: code.

> **Open board** | Open work | 119 | **SF-RISKY-PC-ONLY-1** | **A risky job can go to a cloud builder: only the registry's canDo keeps it on the PC, and the owner can change canDo** |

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
