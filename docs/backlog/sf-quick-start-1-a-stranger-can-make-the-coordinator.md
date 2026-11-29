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

**Tests.** `tests/unit/ReadmeQuickStart.Tests.ps1`, 8 tests:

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

Limit of the checker: a code span that starts with a parameter alone (such
as `-NoBrowser`) has no command, so it is not checked. The full command with
that parameter is checked where the README shows it.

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

**Left out, filed as SF-QUICK-START-2.** The Your actions line in the
bootstrap for the routine coordinator (the prompt file, the triggers, and
"remove every connector"), with its Pester test, waits for SF-COORDINATOR-1.
The run where a person who has not seen the factory follows the README in
`factory-sandbox-new` is not done. Both go to SF-QUICK-START-2. The README
tells a Claude team today to make the routine as `src/routines/README.md`
says.
