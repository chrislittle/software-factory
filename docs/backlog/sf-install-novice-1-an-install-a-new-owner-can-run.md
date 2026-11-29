# SF-INSTALL-NOVICE-1: a new owner installs the factory with one command that names his tools

**DONE 2026-11-29.** PR: feat/sf-install-novice-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-INSTALL-NOVICE-1** | 2026-11-29. **The bootstrap takes -Tools, makes the control issue, moves old settings to version 2 and says whether main is protected; Test-SfFactoryReady says what a target lacks** |

## What is wrong

The architecture review (SF-ARCH-REVIEW-1, findings Q1.2, Q5.1 to Q5.3, Q6.3
and Q9) found that a new owner cannot install the factory alone:

- Without `-AcceptUnproven <key>` the bootstrap stops for every owner, and the
  owner must know keys such as `routines-coordinator`.
- The bootstrap accepts the Azure Functions app as the coordinator, though it
  has no code, and a fixed list gives it the need "none".
- Nothing tells the owner that `main` has no branch protection. On a private
  repository of a GitHub Free account, GitHub refuses branch protection.
- The owner makes the control issue and writes its number into the settings
  file by hand. A version 1 settings file stops the bootstrap.
- Nothing says what a target still lacks.
- Adding a work type needs code in two fixed lists of the bootstrap.
- The module has no manifest fields for the PowerShell Gallery.

## What it must prove

- `-Tools claude`, `-Tools copilot` and `-Tools both` each give a plan with
  only their own tools on; claude and both do not stop; each choice a sandbox
  measured is accepted and named as not proven.
- A not-built choice cannot be accepted: the plan stops and names the role.
- The branch protection line says protected, not protected or Not known, for
  each answer GitHub gives.
- The bootstrap makes the control issue once, writes its number, and finds it
  on a second run; a version 1 settings file moves to version 2.
- `Test-SfFactoryReady` says Passed, Missing or Not known and writes nothing.
- A new catalogue entry needs no code change.
- `Test-ModuleManifest` accepts the manifest, and it exports every Public
  function.
- In the sandbox: `-Tools claude -PlanOnly` and a real run on
  `factory-sandbox-new` (its settings move to version 2, and it gets a control
  issue); `Test-SfFactoryReady` on `factory-sandbox` and
  `factory-sandbox-new`, with the output written here.

## Done (2026-11-29)

**What was built.**

- `Invoke-SfBootstrap -Tools claude|copilot|both` and the same parameter of
  `tools/Install-SfFactory.ps1`. Only the work types of those tools can be
  on. The to-prove choices that a sandbox probe measured (`measuredBy`) are
  accepted, and the report names each one as not proven. With `-Tools`, a
  need inside the choice counts as there (the Copilot coding agent is still
  read from GitHub); a need outside it is off.
- `work-types` v2 (`docs/schema-changes.md`): the proof `not-built`, and the
  optional entry fields `needs`, `agentFile` and `measuredBy`. The catalogue
  and both samples are v2; the Azure Functions app coordinator is
  `not-built`. The reader still reads v1. `Test-SfWorkTypeUsable`, the role
  check and routing never use a not-built entry; accepting one stops the
  plan and names the role.
- `Get-SfBootstrapToolNeed` and `Get-SfAgentFilePlan` read the catalogue,
  not fixed lists (part of SF-CATALOGUE-NEEDS-1; the rest stays open there).
- Branch protection: a new GET in `Private/external/FactoryReadyGitHub.ps1`,
  read by `ConvertTo-SfBranchProtectionState`. One Your actions line:
  protected, not protected, or Not known.
- The control issue: the bootstrap finds an open issue titled
  `Factory control` that the account `gh` runs as, or an owner, made. When
  the settings file in the pull request names none, the pull request step
  makes the issue first and writes its number. The control and lock issues
  are left out of the import. A version 1 settings file is moved to version
  2 in the pull request; a version 2 file is never changed. `-Tools claude`
  and `both` write four default trusted sources.
- `Test-SfFactoryReady -Repository <o/r>`: Passed, Missing or Not known for
  labels, settings file, registry, control issue, CI result job, branch
  protection and coordinator. It writes nothing.
- `SoftwareFactory.psd1`: Description, Author (the project's name),
  CompanyName, Copyright, CompatiblePSEditions, Tags, a placeholder
  ProjectUri, no LicenseUri, and FunctionsToExport naming every Public
  function. No GUID: the identifier test refuses one (SF-MODULE-PACKAGE-1).
- `docs/design.md`: a subsection of section 13, the section 3a line, and
  the Your actions bullet of the control issue.

**Tests.** New: `tests/unit/InstallNovice.Tests.ps1` (64),
`tests/unit/FactoryReady.Tests.ps1` (17), `tests/unit/ModulePackage.Tests.ps1`
(6). Each new test failed against `origin/main`'s code first (run in a copy
of main): 62 of 64, 17 of 17 (the file did not load) and 3 of 6. Changed on
purpose, each with a comment: four tests in `Bootstrap.Tests.ps1` (Copilot
only now stops on the coordinator; the bootstrap makes the control issue;
a version 1 file is moved), the unknown version in `Registry.Tests.ps1`
(now 3), the planted manifest in `Module.Tests.ps1` (it opens
FunctionsToExport so the loader is tested alone), and one line in
`BootstrapRun.Tests.ps1` (the parameter list gets `Tools`; the coordinator
session allowed that one edit, and feat/sf-coordinator-1 also changes that
file). Full suite: 1350 Pester tests and 63 node tests passed.

**Mutation checks: 38 applied, 38 caught.** M1 unmeasured choice accepted;
M2 tools outside the choice kept; M3 not-built kept on; M4 accepting
not-built does not stop; M5 usable accepts not-built; M6 role check names
no not-built; M7 routing action; M8 version 3 read; M9 and M10 v1 with v2
fields or not-built; M11 to M14 the branch protection answers (any 403, any
404, 200, any exit code); M15 the protected line; M16 to M18 the control
issue author, title case and lowest number; M19 trusted sources for every
choice; M20 version 1 not moved; M21 issue never made; M22 control and lock
issues imported; M23 the pull request step makes no issue; M24 number not
written; M25 protection not passed to the plan; M26 the run never asks for
the issue; M27 the later issue line; M28 agent files from no catalogue; M29
every need is claude; M30 to M36 the readiness answers (unknown issue read,
failed read, incomplete CI result, not-built coordinator, unknown
protection, issue 404, missing label); M37 manifest misses a cmdlet; M38
the install tool drops -Tools. The first mutation run read no counts
(colour codes in the output); it was fixed and run again.

**The sandbox run (2026-11-29).**

- `factory-sandbox-new` had settings v1 and a registry v1. The first
  `-Tools claude -PlanOnly` stopped at "The branch factory/bootstrap is in
  ... Delete the branch": the branch of the merged pull request 1 was still
  there. Its head was in main (main 1 ahead, 0 behind); with the
  coordinator session's go, the branch was deleted (it can be restored from
  pull request 1). SF-BOOTSTRAP-BRANCH-REUSE-1 is filed.
- `-Tools claude -PlanOnly` then planned two labels (`factory:paused`,
  `factory:release-stop`), one changed file (`.factory/settings.json`), the
  control issue, and the line "main is not protected. Any account with write
  access can push to it. Branch protection needs GitHub Pro or Team, or a
  public repository." The target's own registry stayed as it was.
- The real run made the two labels, issue 2 `Factory control` (author: the
  account gh runs as), and pull request 3. Its settings file is version 2:
  the owner, controlIssue 2, four trusted sources, versionInWork null; every
  other field kept. CI result passed on its head c43e294. A second
  `-PlanOnly` while it was open vouched for it, found issue 2, and made
  nothing. The coordinator session merged pull request 3 at c43e294. A third
  `-PlanOnly` planned no label and no file.
- `Test-SfFactoryReady` after the merge:
  - `factory-sandbox`: Labels Missing (`factory:release-stop`); settings
    file, registry, control issue (#27), CI result job and coordinator
    (routines coordinator, not proven, accepted) Passed; branch protection
    Missing (not protected).
  - `factory-sandbox-new`: labels, settings file, registry, control issue
    (#2) and CI result job Passed; branch protection Missing (not
    protected); coordinator Missing (no coordinator.lockIssue in the
    settings, which Your actions also says).
  - Before the merge, `factory-sandbox-new` said: settings file Missing
    (version 1), control issue and coordinator Not known.
- Both sandboxes answered the branch protection read with HTTP 403 "Upgrade
  to GitHub Pro or make this repository public to enable this feature."
  The 404 "Branch not protected" answer is not measured.

**Found on the way, and filed.**

- SF-BOOTSTRAP-BRANCH-REUSE-1: a merged `factory/bootstrap` branch stops
  every later bootstrap run.
- SF-MODULE-PACKAGE-1: a package of `src/SoftwareFactory` alone cannot find
  the schemas it reads, and the manifest needs a GUID allowance.
- SF-TOOLS-COPILOT-1: `-Tools copilot` stops on the coordinator (no built
  coordinator without Claude, and no measured Copilot reviewer or release
  scan); the item asked that each choice gives a plan that does not stop,
  which is true for claude and both only.
- `Get-SfCoordinatorSettingsProblem` keeps its fixed set of coordinator
  keys; it is unchanged here and stays in SF-CATALOGUE-NEEDS-1.
- When feat/sf-coordinator-1 merged, `Invoke-SfCoordinatorRun` was added to
  FunctionsToExport in the merge of main (merge round below).

**Review round 1 (independent review of c9ae5a2: FIX FIRST).**

- MUST FIX 1: no test proved that the default trusted sources replace only
  an empty list. Fixed with a test: a version 1 file with one trusted source
  keeps it, unchanged. Mutation R1 (`if ($true)`) caught.
- MUST FIX 2: with `-Tools copilot` or `both` and no Copilot coding agent
  found, the owner read "You accepted ... but its product is missing". Now
  the `-Tools` path says "You chose -Tools <choice>. The bootstrap did not
  find the GitHub Copilot coding agent, so it set it off." The accepted
  sentence stays for a key named with `-AcceptUnproven`. Tests for both.
  Mutations R2 and R3 caught.
- Note (a): the branch protection read also reads the ruleset rules
  (`GET repos/<o>/<r>/rules/branches/<branch>`). Protected when either read
  finds a rule; not protected only when both say so; else Not known. Tests
  for each answer and each join. Measured 2026-11-29: both sandboxes answer
  the rulesets read with the same HTTP 403 plan message, and the joined
  answer is not protected. Mutations R4 to R8 caught. Design section 13
  says so.
- Note (b): `Set-SfSettingsControlIssue` now changes only the one line
  `"controlIssue": null` (and refuses a text with no such line), and the v1
  move reads the file as objects, which keep the field order on every
  PowerShell 7 version. Tests for both. Mutations R9 to R11 caught.
- Note (c): adding `Invoke-SfCoordinatorRun` to `FunctionsToExport` when
  feat/sf-coordinator-1 merges is now in SF-MODULE-PACKAGE-1.
- Note (d): filed SF-ROUTE-NOT-BUILT-1 (`Select-SfWorkType` is not changed
  here; another branch edits it).
- Note (e): filed SF-SANDBOX-REGISTRY-V2-1 (version 1 registries keep the
  Azure Functions coordinator to-prove).
- Mutation checks of this round: 11 applied, 11 caught.

**Merge round (feat/sf-coordinator-1 on main).** `origin/main` merged with no
conflict. `Invoke-SfCoordinatorRun` is in `FunctionsToExport`, and
SF-MODULE-PACKAGE-1 says so. The security pass of a2b5a23 was CLEAN. Its one
note: the bootstrap now writes the owner's login with the Claude GitHub App
as the default trusted sources (`-Tools claude` or `both`), so when
SF-VERDICT-SOURCE-1 changes the source of a record, the bootstrap defaults
(`Get-SfDefaultTrustedSource`) must change too. That sentence is now in
SF-VERDICT-SOURCE-1.