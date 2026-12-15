# SF-ROUTE-RUNNER-HOST-1: a builder on a runner takes risky jobs and complex jobs after its probe passes

**OPEN.** Filed 2026-12-15 by SF-ROUTE-BUILDER-HOST-1. Kind: code.

> **Open board** | Open work | 120 | **SF-ROUTE-RUNNER-HOST-1** | **A builder on a GitHub-hosted runner or on the owner's builder-only runner pool gets no risky job and, by default, no complex job, until its probe passes** |

## What it is

On 2026-12-15 the owner decided (SF-ROUTE-BUILDER-HOST-1, choice A;
design section 12): a probe must show that a builder of a host cannot change
a rule or read a secret of the target. After that probe, the builder of that
host takes risky jobs and complex jobs.

Probe 6 of SF-ACTION-BUILDER-SANDBOX-1 showed it for host 3, Anthropic's
cloud. So routing gives a risky job only to a builder whose `runsOn` is `pc`
or `anthropic-cloud` (`Get-SfRiskyJobPlace`, and the app's
`RISKY_JOB_PLACES`, held to `tests/fixtures/risky-job-places.json`). The
default of the setting `complexity` lets a complex job run on the PC and in
Anthropic's cloud only.

The runner hosts are not measured yet:

- host 1, a GitHub-hosted runner (`runsOn` `github-hosted-runner`);
- host 2, the owner's builder-only pool of ephemeral single-use self-hosted
  runners. Whether it gets its own `runsOn` value is decided in
  SF-SETTINGS-BUILDER-RUNNER-1.

Probes 1 to 5 of SF-ACTION-BUILDER-SANDBOX-1 need the Claude Code GitHub
Action builder, which is not built (SF-ACTION-BUILDER-1). The Copilot cloud
agent runs on host 1 or host 2 too; its own probe is part of the same
question.

The design has no field that records a probe for each host. The list of
places is a rule of the code today. When a runner host passes, this item
adds it to that list, or makes a place for the proof of each host (design
first).

## What it must prove

- Design section 7 (Which builder takes a risky job or a complex job) and
  section 12 name the runner host and the date of its probe, with the
  measured result of each check.
- `Get-SfRiskyJobPlace`, `RISKY_JOB_PLACES` and the fixture list the new
  place. The Pester and node tests that read the fixture pass, and a
  mutation that takes the place out fails them.
- If the default of the setting `complexity` changes: the schema, the
  reader, the app, the samples and `docs/schema-changes.md` say the new
  default, with a test of each.
- A host whose probe did not pass stays out, with a test.
- When `schemas/work-types.schema.json` next bumps its version, the
  description of `canDo` says that the place rule of a risky job
  (`Get-SfRiskyJobPlace`) overrides `risky-path`.
- A change of the default of `complexity` is a new settings version, as
  version 8 was (`docs/schema-changes.md`). A file of an older version keeps
  its old default.
