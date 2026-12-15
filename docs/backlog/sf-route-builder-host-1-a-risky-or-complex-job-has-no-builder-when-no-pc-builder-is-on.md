# SF-ROUTE-BUILDER-HOST-1: the owner decides which builder takes a risky job or a complex job when no PC builder is on

**DONE 2026-12-15.** PR: feat/sf-route-builder-host-1-cloud-builders-take-hard-jobs. Filed 2026-12-14 by SF-BUILDER-HOST-1. Kind: owner decision, then design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTE-BUILDER-HOST-1** | 2026-12-15. **A builder in Anthropic's cloud now takes risky jobs and complex jobs; a builder on a runner waits for its probe** |

## What it is

Routing sends a risky job only to a PC builder: the owner decided on
2026-11-30 that a risky job never goes to a cloud builder (SF-JOB-FACTS-1).
The default of the setting `complexity` lets a complex job run only on the
PC (design section 7, How the coordinator routes a job).

On 2026-12-14 the owner decided that no PC builder is on by default (design
section 7, Where builders run by default; SF-BUILDER-HOST-1). So with the
defaults, a risky job and a complex job get no builder. Each waits, and its
reason says that only a PC builder can take it and that it is off.

This reverses or keeps a decision of the owner, so the owner decides
(design section 12).

## The choices

| Choice | What happens |
|---|---|
| A (recommended): after SF-ACTION-BUILDER-SANDBOX-1 passes, the builder of the target's host (a GitHub-hosted runner, a builder-only runner pool of the owner, or Anthropic's cloud) can take a risky job and a complex job | No job waits for the PC. A risky job still gets the security pass, and the guard still checks it. The probe shows whether that builder can change a rule or read a secret. |
| B: keep both rules | A risky job and a complex job wait until the owner turns a PC builder on. |
| C: a complex job can go to a runner; a risky job stays on the PC | A risky job waits until the owner turns a PC builder on. |

## What it must prove

- The owner's answer is recorded in design section 12, with the date.
- If the rules change: design section 7 (routing, the setting `complexity`
  and its defaults) says the new rules first. Pester tests and a mutation
  check for each rule in `Select-SfWorkType` and the settings defaults.
  SF-RISKY-PC-ONLY-1 is changed to match.
- The user guide (the risky label step, Routing rules) says the new rule.

## Done (2026-12-15)

**The owner's decision.** On 2026-12-15 the owner chose A, in the
conversation through a question card. A probe must show that a builder of a
host cannot change a rule or read a secret. After that probe, the builder of
that host takes risky jobs and complex jobs. A risky job still gets the
security pass, and the guard still checks it. Design section 12 records it.

**The measurement that makes it apply now.** Probe 6 of
SF-ACTION-BUILDER-SANDBOX-1 ran on 2026-12-15 in `factory-sandbox-public`,
from a Claude cloud scheduled task session (host 3, `anthropic-cloud`).
Anthropic's proxy refused with HTTP 403 each write (a new ruleset, a new or
changed environment, a secret, a change of the repository settings, a change
of the Actions permissions, a new webhook) and the reads of the secret list,
the secret public key, the Actions permissions and the Actions variables. It
allowed the read of the ruleset list. That item and design section 7, Host
3, record the results; this item only cites them. The runner hosts are not
measured: probes 1 to 5 need the Claude Code GitHub Action builder, which is
not built.

**What changed.**

- `docs/design.md`, design first: section 7 has a new part, Which builder
  takes a risky job or a complex job, and the routing line, How the
  coordinator routes a job (the defaults and the new risky filter, with its
  reason), the path rules and the floor paragraph say the new rule. Section
  9 gives the new default of a complex job. Section 12 records the decision.
- `Select-SfWorkType`: a risky job goes only to a builder whose `runsOn` is
  `pc` or `anthropic-cloud` (`Get-SfRiskyJobPlace`, new). The rule is in the
  code and runs before the places of the settings, so neither `canDo` nor
  the setting `complexity` can open another place. With no builder left, the
  job waits for the owner: "The job waits for the owner. A risky job runs
  only on the owner's PC or in Anthropic's cloud. No work type there can take
  it." The first-match order and every other rule stay.
- The default of `complexity.complex.runsOn` is `pc` and `anthropic-cloud`:
  the reader (`Get-SfTargetSettingsField`), the schema's `default` and the
  description of `complexity`, the sample `target-settings.json`, the app's
  `COMPLEXITY_DEFAULTS`, and the demo data (`tools/Update-SfAppDemo.ps1` run).
  This is settings version 8 (review round 1, below); a file of version 2
  to 7 keeps the PC only.
- The catalogue and both registry samples give `risky-path` to the Claude
  cloud builder. It is still to prove (SF-CLOUD-BUILDER-1), so routing uses it
  only when the owner accepts it.
- The app: `RISKY_JOB_PLACES` and `riskyJobPlace`. The Routing rules screen
  says where a risky job may go, and "A risky job" shows in Can take (Routing
  rules and Work types) only for a builder on the PC or in Anthropic's cloud.
- `tests/fixtures/risky-job-places.json` holds the module and the app to one
  list, with a case for each `runsOn` of the work-types schema.
- The user guide: the Routing rules page and the risky label step.
- SF-RISKY-PC-ONLY-1 is closed in this branch: its rule is now the rule of
  the code, re-scoped to the PC and Anthropic's cloud.

**Tests.** `tests/unit/Registry.Tests.ps1`: a new Context (the places equal
the fixture; the fixture names each place of the schema; for each place, a
builder that lists `risky-path` gets a risky job only at the PC or in
Anthropic's cloud, with the exact reason; the place alone keeps the job off;
a GitHub-hosted runner builder first in order loses a risky job to the PC
builder; the Claude cloud builder takes a risky simple and complex job when
accepted; the catalogue and both samples give `risky-path` exactly to the
builders on the PC and in Anthropic's cloud). Rule 3 rewritten to the new
default; older tests that used a complex or risky job to mean "PC only" now
use a job that needs a PC tool, each with a comment.
`tests/unit/Route.Tests.ps1`: complex and risky jobs reach the Claude cloud
builder when accepted; a Copilot coding agent that lists `risky-path` never
gets a risky job; the default places with the cloud builder accepted or not.
`tests/unit/Settings.Tests.ps1` and `tests/unit/InstallNovice.Tests.ps1`: the
new default; the "one value set" test now sets a value that disagrees with
the default. `tests/js/app-job-facts.test.js`: the page's places equal the
fixture, each case of `riskyJobPlace`, Can take on both screens for each
place, and the sentence on the screen. Each new test failed before the code.

**Mutation checks: 12 applied, 12 caught.**

| Mutation | Result |
|---|---|
| M1 the risky place filter removed | caught (Registry 6, Route 1) |
| M2 a GitHub-hosted runner added to `Get-SfRiskyJobPlace` | caught (Registry 7, Route 1) |
| M3 Anthropic's cloud taken out of `Get-SfRiskyJobPlace` | caught (Registry 10, Route 3) |
| M4 the risky wait does not wait for the owner | caught (Registry 4, Route 1) |
| M5 the reader's complex default back to the PC only | caught (Settings 3, Registry 6, Route 4) |
| M6 the schema's complex default back to the PC only | caught (Settings 1, node 1) |
| M7 the app's risky places with a GitHub-hosted runner | caught (node 2) |
| M8 the app's Can take filter of a risky job removed | caught (node 1) |
| M9 the app's `riskyJobPlace` compares with no case | caught (node 1) |
| M10 the app's complex default back to the PC only | caught (node 2) |
| M11 the Work types screen passes no place to `canDoWords` | caught (node 1) |
| M12 the catalogue gives the Claude cloud builder no `risky-path` | caught (Registry 1) |

**Found on the way, and left out.**

- SF-ROUTE-RUNNER-HOST-1 (filed here): a builder on a GitHub-hosted runner
  or on the owner's builder-only runner pool gets no risky job and, by
  default, no complex job, until its probe passes. The design has no field
  for a probe of each host, so the list of places is a rule of the code.
- SF-GUARD-RISK-LABEL-1 (filed here): the guard asks for the security pass
  only on a changed risky path, so a job that only the decider made risky
  merges with a review only. SF-RISKY-PC-ONLY-1 named this gap; a builder in
  Anthropic's cloud can now build such a job.
- The guide picture `docs/images/guide/routing-rules.png` still shows the
  Claude cloud builder with no risky job and a complex job on the PC only.
  SF-GUIDE-IMAGES-1 (open) makes the guide pictures again from the demo.
- Design section 7, "What is not built, and where it is": review round 1
  took this item off the list, after the branch that owned the list merged.

**Review round 1 (2026-12-15).** The independent review said FIX FIRST.
Each finding, and what was done:

- MUST FIX 1, hard rule 1: the new default kept `schemaVersion` 7, so an
  old file changed its meaning with no version step. Fixed: the settings
  schema is version 8. The reader reads versions 2 to 8 and refuses 9 by
  its number. `Get-SfComplexPlaceDefault` (new) gives the PC only for a
  file of version 2 to 7 that does not give the complex places, and the PC
  and Anthropic's cloud for version 8. The reader puts the old default back
  for an old file. The bootstrap writes version 8. Its new move
  `ConvertTo-SfSettingsVersion8` writes `["pc"]` into a version 7 file that
  does not give the places, so the moved file means the same. The three
  samples and the demo data are version 8. The app's `complexPlaceDefault`
  (new) shows the default of the file's version, and Not known for a
  version it does not know. `tests/fixtures/complex-places-by-version.json`
  holds the module and the app to one rule. `docs/schema-changes.md` has a
  normal `v7 -> v8` entry, and the exception paragraph and the third
  heading form are gone. Design sections 7 and 9 say the default is by
  version.
- SHOULD FIX 2: the user guide said that a builder on a runner never gets
  a risky job. A `worker:` label set by hand skips routing, so that was not
  true. The guide now says that routing never gives one, and that a label
  set by hand skips the check. SF-ROUTE-PIN-1's What it must prove now
  says that a pinned type is checked against `Get-SfRiskyJobPlace`.
- Note 3: this item is off the design's "What is not built" list.
- Note 4: SF-GUIDE-IMAGES-1 names `docs/images/guide/routing-rules.png`.
- Note 5: `schemas/work-types.schema.json` is not changed. SF-ROUTE-RUNNER-HOST-1
  says that the `canDo` description must name the place rule at that
  schema's next version step.

Round 1 tests. `tests/unit/SettingsVersion8.Tests.ps1` (new): the schema is
version 8 and its default is the fixture's newest case; the default of each
version 2 to 8; the reader's default for each version with no complexity,
with complexity but no complex places, and with the places given; versions 9
and 0 refused with the exact sentence; no default for versions 1 and 9; the
move of a version 7 file with no complexity, with a part of it, and with the
places given (each read the same before and after); the move refuses a text
of another version and gives the same text twice; the moves of a version 6
file reach version 8; a version 8 text comes back as it is.
`tests/js/app-job-facts.test.js`: `complexPlaceDefault` for each fixture case
and for each value with no default; the screen for versions 5, 7 and 8; Not
known for version 9. Tests that named version 7 as the newest now name 8,
each with a comment. Each new test failed before the code.

**Round 1 mutation checks: 16 applied, 16 caught.**

| Mutation | Result |
|---|---|
| R1 the reader refuses version 8 | caught (SettingsVersion8 7, Settings 296) |
| R2 the reader does not put the old default back | caught (SettingsVersion8 12, Settings 1) |
| R3 the reader treats version 7 as new | caught (SettingsVersion8 5) |
| R4 the reader writes over the complex places that an old file gives | caught (SettingsVersion8 3) |
| R5 the reader gives back version 7 | caught (SettingsVersion8 7, Settings 5) |
| R6 version 8 gets the old default (`Get-SfComplexPlaceDefault`) | caught (SettingsVersion8 1) |
| R7 an unknown version gets a guessed default | caught (SettingsVersion8 2) |
| R8 the move writes no complexity into a file that has none | caught (SettingsVersion8 2, InstallNovice 9) |
| R9 the move adds no complex rule when the file has only simple | caught (SettingsVersion8 1) |
| R10 the move adds no places to a complex rule without them | caught (SettingsVersion8 1) |
| R11 the moves stop at version 7 | caught (SettingsVersion8 1, InstallNovice 9) |
| R12 the bootstrap writes version 7 | caught (Bootstrap 2, InstallNovice 1) |
| R13 the schema stays version 7 | caught (SettingsVersion8 1, Settings 20, InstallNovice 2) |
| R14 the app gives an old file the new default | caught (node 3) |
| R15 the app guesses a default for an unknown version | caught (node 2) |
| R16 the screen uses the version 8 default for every file | caught (node 3) |

The full suite after `origin/main` was merged: 4985 passed, 0 failed, 1
skipped; the 10 node files passed.
