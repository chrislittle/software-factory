# SF-PC-COPILOT-SIGNIN-1: the PC command cannot check the sign-in of Copilot CLI, so a signed-out Copilot CLI builder still loses a round

**OPEN.** Filed 2026-12-08 by SF-PC-TOOL-SIGNIN-1. Kind: code and probe.

> **Open board** | Stage 1: pieces | 105 | **SF-PC-COPILOT-SIGNIN-1** | **A Copilot CLI builder on the PC starts with no check of its sign-in, and a signed-out one loses a round** |

## What is wrong

SF-PC-TOOL-SIGNIN-1 made the PC command ask the `claude` command if it is
signed in, before the claim. It found no sourced way to ask Copilot CLI the
same:

- Copilot CLI 1.0.117 lists the commands `login`, `help`, `init`, `config`,
  `update`, `version` and others in `copilot --help`. None of them reads
  the sign-in (read on the PC on 2026-12-08).
- `copilot login --help` says that Copilot CLI uses a token from
  `COPILOT_GITHUB_TOKEN`, `GH_TOKEN` or `GITHUB_TOKEN`, or one that
  `copilot login` stored. It names no command that says if a token is there
  or still works.

A check that always gives Not known would stop the Copilot CLI builder on
every run. So the command does not check its sign-in. A signed-out Copilot
CLI builder still gets a claim, a clone and a start, ends in seconds, and the
job loses a round, as SF-PC-WORKER-SANDBOX-1 measured for `claude`.

## What to build

- Find a read of the Copilot CLI sign-in with a source: a command or a
  documented output of a newer Copilot CLI, or a documented file. Cite its
  page or its `--help` with the date.
- Measure it on the PC, signed in and signed out, and record both answers.
- Give `Get-SfPcWorkerTool` the value `copilot` for `needs` `copilot-cli`,
  and give `Read-SfPcToolSignIn` and `ConvertFrom-SfPcToolSignIn` its read.
- Change design section 7 (How the PC command works, the sign-in bullet).

## What it must prove

- A test with the boundary mocked: Copilot CLI signed out, the command posts
  no claim, clones nothing and runs no start script; its report has the
  sign-in line.
- A test: a read that fails gives Not known and no claim.
- A mutation check for each rule.
- On the PC: the read of Copilot CLI signed in and signed out, recorded with
  the version.
