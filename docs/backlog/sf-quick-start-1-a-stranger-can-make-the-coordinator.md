# SF-QUICK-START-1: Your actions and a quick start tell a stranger how to make the coordinator

**DONE 2026-11-29.** PR: docs/sf-quick-start-1. Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: documents and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-QUICK-START-1** | 2026-11-29. **README.md has a quick start for a Claude, a Copilot or a mixed team, and a test fails when it shows a parameter that a command does not have** |

## What it is

The review found that no step tells a stranger to make the coordinator. The
routine form on claude.ai includes every connector by default (measured,
design section 5).

- The bootstrap's Your actions get one line for the chosen coordinator host:
  for a routine, the exact prompt file (`src/routines/coordinator.prompt.md`),
  the triggers, and "remove every connector"; for the GitHub Actions host,
  the workflow the bootstrap wrote (SF-ACTIONS-HOST-1).
- `README.md` gets a quick start of at most 12 lines, with the one install
  command (design section 14.6).

It needs SF-COORDINATOR-1 merged first.

## What it must prove

- A Pester test: a bootstrap plan with the routine coordinator on has the
  Your actions line with the prompt file and "remove every connector".
- The quick start has at most 12 lines: a test counts them.
- A person who has not seen the factory makes the coordinator from these
  lines alone in `factory-sandbox-new`.

## Done (2026-11-29)

**What was built.** `README.md` has a Quick start of 10 steps, then these
sections: Install the tools, Get the factory, The bootstrap, Three kinds of
team (Claude only, Copilot only, Both), After the bootstrap pull request is
merged (the readiness check, `Start-SfApp`, the merge command), and Where
Your actions are. It says only what is true on `main` today:

- The repository is private, and the module is not on the PowerShell
  Gallery yet (SF-GALLERY-PUBLISH-1). The clone is the way to get it.
- PowerShell 7, `gh` and `git` come from the vendors' own pages, each read
  2026-11-29: Microsoft Learn for PowerShell 7 (WinGet on Windows, the PKG
  package on macOS), the GitHub CLI install files for `gh`, and git-scm.com
  for `git` on Windows. `git` on macOS and Linux is "not verified". A
  GitHub URL of the GitHub CLI repository would fail NoLiveIdentifiers (its
  account is not on the publisher list), so the README names the files and
  the home page https://cli.github.com instead.
- What each team still cannot do comes from the open items: the routine is
  not made by the bootstrap and is not proven (SF-COORDINATOR-1,
  SF-BOOTSTRAP-ROUTINE-1); a routine cannot make the merge call; Copilot code
  review is not measured as the reviewer (SF-TOOLS-COPILOT-2); no builder
  starts before builders cannot push workflow files
  (SF-ACTIONS-HOST-IDENTITY-1); the merge call of the GitHub Actions host is
  not measured (SF-ACTIONS-HOST-MERGE-1).
- The product names stay the design's: "routine" and "Copilot coding agent".
  Design section 14.5 keeps "routine" until SF-PRODUCT-NAMES-1.

**The commands, proven on main (d89b3a8).** Each with `-PlanOnly`, against
`factory-sandbox-new`, with no write. Each run ended with exit code 0 and
"It did not make the labels or the pull request":

- `./tools/Install-SfFactory.ps1 -Repository <owner>/factory-sandbox-new -Tools claude -PlanOnly`,
  the same with `-Tools copilot` and with `-Tools both`.
- `./tools/Install-SfFactory.ps1 -Repository <owner>/factory-sandbox-new -Tools copilot -AcceptUnproven copilot-code-review, code-scanning-release-scan -PlanOnly`.
- `Invoke-SfBootstrap -Repository <owner>/factory-sandbox-new -Tools both -PlanOnly`
  from the module: Applied was false.
- `Test-SfFactoryReady -Repository <owner>/factory-sandbox-new` (it only
  reads): 6 Passed, and branch protection Missing.

`factory-sandbox-new` has its own registry, so `-Tools` changes nothing
there. So the plan of each team for a NEW target was read offline: the
module's own `New-SfBootstrapPlan` and `ConvertTo-SfBootstrapReport`, with a
target that has no factory file. It showed: Claude only and Both put the
routine coordinator on; Copilot only stops on the reviewer and the release
security scan, and with the two `-AcceptUnproven` keys it plans the GitHub
Actions coordinator; `-AcceptUnproven github-actions-coordinator` with
`-Tools claude` or `both` sets the routine off. The README says each of
these. `Start-SfApp` and `./tools/Merge-SfJob.ps1` have no `-PlanOnly`, and
the merge command can merge, so neither was run: the test below checks
their parameters against the real commands.

**Tests.** `tests/unit/ReadmeQuickStart.Tests.ps1`:

- The Quick start section has at most 12 lines with text.
- Every factory command in a code span or code block of `README.md` is
  parsed with the PowerShell parser and checked against the real command
  (`Get-Command`): it exists, it has every parameter shown, every mandatory
  parameter is shown, a `-Tools` value is in its ValidateSet, and each
  `-AcceptUnproven` key is in the work-type catalogue. The install command,
  `Test-SfFactoryReady`, `Start-SfApp` and the merge command must each be
  found. Planted defects prove the checker finds each kind.
- While SF-GALLERY-PUBLISH-1 is open, `README.md` says "not on the
  PowerShell Gallery"; when it is closed, it must not.

- A fragment (a code span that starts with a parameter, such as
  `-NoBrowser` or `-AcceptUnproven github-actions-coordinator`) is checked
  against the parameters of the factory commands the README shows, with the
  same value checks. A choice placeholder such as `<claude|copilot|both>` is
  checked value by value. The first version skipped fragments (the review
  round below); the file now has 11 tests.

**Mutation checks: 12 applied, 12 caught.** Each made the named test fail:

1. A Quick start of 13 lines: the length test.
2. `-PlanOnlyX` in a README command: the parameter test.
3. `-Tools all`: the parameter test.
4. A work type key the catalogue lacks: the parameter test.
5. The merge command without `-PullRequest`: the parameter test.
6. The Gallery sentence removed: the Gallery test.
7. `Install-SfFactory.ps1` renames `-PlanOnly` to `-DryRun` (drift of the
   tool): the parameter test and the planted correct command.
8. The checker skips the mandatory check: the planted defects.
9. The checker skips the ValidateSet check: the planted defects.
10. The checker skips the catalogue check: the planted defects.
11. The checker takes an unknown command as fine: the planted defects.
12. The merge command removed from the README: the test that each command is found.

**Review round 1 (independent review of 4989a05: FIX FIRST).**

- MUST FIX 1, the test skipped fragments: `-AcceptUnproven
  github-actions-coordinatr`, `-NoBrowsr` and `-Tools all` passed. Fixed:
  the checker now checks every fragment and every value of a choice
  placeholder (above). Mutations, 6 applied, 6 caught: R1 the key
  `github-actions-coordinatr`, R2 `-NoBrowsr`, R3 `-Tools all` in a
  fragment, R4 `<claude|copilot|all>` in the Quick start command (each fails
  the README parameter test); R5 the checker skips fragments, R6 the checker
  does not expand a choice placeholder (each fails the planted tests).
- MUST FIX 2, a person cannot install a GitHub App on another account's
  repository. Fixed: the README says that the person installs the Claude
  GitHub App on the target; for the factory repository, its owner installs
  it, or the person uses a copy of the factory. GitHub's page on installing
  an App is cited, read 2026-11-29. Neither way is proven for a second
  account: filed as SF-ROUTINE-OTHER-ACCOUNT-1. The README also says that
  the GitHub Actions coordinator does not read the factory repository.
- SHOULD FIX 1: a new section "What no coordinator does yet" says that a
  job goes from Ready to Building and then waits for the owner
  (SF-STEP-INPUT-1), that no pull request opens (SF-COORDINATOR-2), and that
  the guard gets no merge proof (SF-COORDINATOR-GUARD-1). Source: the Done
  section of SF-COORDINATOR-1. Both coordinator lines link to it.
- SHOULD FIX 2: the Quick start chooses the team first, then shows
  `-Tools <claude|copilot|both>`.
- SHOULD FIX 3: Install the tools names Claude Code and GitHub Copilot CLI
  on the builder PC, and says that with `-Tools` the bootstrap does not check
  them (`Test-SfBootstrapToolPresent`: a `-Tools` choice counts its needs as
  met).
- NOTES: the readiness check is a vertical list; the minutes line says "In a
  private repository".

**Left out, filed as SF-QUICK-START-2.** The Your actions line in the
bootstrap for the routine coordinator (the prompt file, the triggers, and
"remove every connector"), with its Pester test, waits for SF-COORDINATOR-1.
The run where a person who has not seen the factory follows the README in
`factory-sandbox-new` is not done. Both go to SF-QUICK-START-2. The README
tells a Claude team today to make the routine as `src/routines/README.md`
says.
