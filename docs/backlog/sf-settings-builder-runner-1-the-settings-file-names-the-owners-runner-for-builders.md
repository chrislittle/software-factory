# SF-SETTINGS-BUILDER-RUNNER-1: the settings file names the labels of the owner's builder-only runner pool

**OPEN.** Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: schema and code.

> **Open board** | Open work | 124 | **SF-SETTINGS-BUILDER-RUNNER-1** | **A target cannot say that its builders run on a builder-only pool of the owner's runners: the settings file has no field for those labels** |

## What is wrong

The owner decided on 2026-12-14 that a builder never runs on a runner that
runs the target's CI. On a private target, the Copilot cloud agent runs
on the owner's builder-only pool of ephemeral single-use self-hosted
runners, which never runs CI. A Claude builder uses the pool only when the
owner chooses it (design section 7, Where builders run by default, host 2;
SF-BUILDER-HOST-1). `copilot-setup-steps.yml` and the builder workflow put
the pool's runner labels in `runs-on`, and the starter registers its
machines with them (SF-BUILDER-RUNNER-STARTER-1).

The settings file (schema `target-settings`) has no field for those
labels. Its CI runners entries are for CI, and design rule 3 keeps the
target's own CI runners for CI only. The registry's `runsOn` has
`github-hosted-runner` and no value for a self-hosted runner.

## What it must prove

- The design first: section 7 and section 9 name the field, its default
  (none), and whether host 2 needs its own `runsOn` value in the registry.
- The schema change bumps `schemaVersion`, with an entry in
  `docs/schema-changes.md`, a sample, a move for the old version, and a
  test. Check the next version against the other open branches first.
- A reader refuses a builder label that is also a CI runner label of the
  same settings file, or a label that a CI workflow of the target names in
  `runs-on`. The job waits for the owner, and the reason names the label.
  A CI workflow that cannot be read makes the check Not known, never a
  pass.
- A reader refuses the field on a public target, by name, because GitHub
  says that self-hosted runners "should almost never be used for public
  repositories" (https://docs.github.com/en/actions/reference/security/secure-use,
  read 2026-12-14). The job waits for the owner.
- A reader checks `copilot-setup-steps.yml` as well as the builder
  workflows: it names only the pool's labels.
- A label value is plain text from a file: the workflow template never
  puts it into a `run:` step through `${{ }}`.
- Pester tests and a mutation check for each rule.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 3 (blocks the main goal): a Windows target has no builder off the PC. `src/routines/cloud-worker.prompt.md` steps 3 and 9 install Linux PowerShell and the factory's own test tools for every target; the runner pool is Ubuntu (design line 3772); routing knows only `pc-tools` and `local-suite` (`JobRouting.ps1:236-246`); the PC worker clone limit is 180 seconds and the path limit is 160 (`PcWorkerStart.ps1:50,141-146`); the factory's CI runs on Linux only.
