# SF-ROUTINE-PWSH-1: the coordinator routine installs PowerShell by a pinned version and a checked file

**DONE 2026-11-29.** PR: fix/sf-routine-pwsh-1. Filed 2026-11-29 by SF-COORDINATOR-1. Kind: code and probe.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTINE-PWSH-1** | 2026-11-29. **The coordinator prompt installs PowerShell 7.5.4 from its exact file, checks its SHA256 hash, and stops on a failure** |

## What it is

The coordinator routine's prompt (`src/routines/coordinator.prompt.md`)
tells the routine to download the newest stable PowerShell release from the
PowerShell GitHub release page when `pwsh` is not on PATH. The cloud
environment's network allows that host (measured by the coordinating
session for SF-COORDINATOR-1); it refuses the PowerShell Gallery
(SF-CLOUD-BUILDER-1).

"The newest" changes by itself, and nothing checks the file. CI pins the
versions it installs (AGENTS.md section 3). The routine should do the same:
one version, and the file's SHA-256 checked against the value the release
publishes, before it runs.

Whether the "Default" cloud environment already has `pwsh` is not measured.

## What it must prove

- A probe in `factory-sandbox`: a routine run says whether `pwsh` is on PATH
  in the "Default" environment.
- The prompt names one version and the check of its SHA-256, and a test of
  the prompt fails when the version or the check is missing.
- The version is changed in one place only.
