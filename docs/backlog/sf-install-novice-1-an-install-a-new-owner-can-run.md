# SF-INSTALL-NOVICE-1: a new owner installs the factory with one command that names his tools

**OPEN.** Filed 2026-11-29 by SF-ARCH-REVIEW-1. Kind: code.

> **Open board** | Stage 1: pieces | 15 | **SF-INSTALL-NOVICE-1** | **The bootstrap stops for every owner unless he knows internal work type keys** |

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
