# SF-WINDOWS-BUILDER-CLAUDE-1: a Claude builder can build a Windows target while the owner's PC is off

**OPEN.** Filed 2026-12-16 by SF-ARCH-REVIEW-1 (finding 3). Kind: design, probe and code.

> **Open board** | Stage 1: pieces | 65 | **SF-WINDOWS-BUILDER-CLAUDE-1** | **An owner who uses only Claude has no builder for a Windows target while the PC is off** |

## What is wrong

The architecture review of 2026-12-16 (SF-ARCH-REVIEW-1, finding 3) found
that a Windows target has no builder off the PC. The lines are of `main` at
c2fc9f2:

- `src/routines/cloud-worker.prompt.md` steps 3 and 9 install Linux
  PowerShell and the factory's own test tools for every target.
- The runner pool is Ubuntu (design line 3772).
- Routing knows only `pc-tools` and `local-suite` (`JobRouting.ps1:236-246`).

SF-WINDOWS-BUILDER-RUNNER-1 covers a builder on a GitHub-hosted runner. No
item covers the path for an owner who uses only Claude: a cloud scheduled
task, or Claude Code in a GitHub Actions job on a Windows runner, that
builds and tests a Windows target.

## What to do

- Write in `docs/design.md` which Claude builder can run a Windows target's
  tests off the PC, and what it needs. Cite each vendor fact with its page
  and the date read, or say it is not verified.
- Make the cloud worker prompt install only what the target's settings file
  names, not the factory's own test tools for every target.
- Route a Windows target to that builder.

## What it must prove

- A sandbox run: a Claude builder, with the PC off, builds one job of a
  sandbox target whose tests need Windows, and the tests run on Windows.
- A unit test: the router sends a job of a Windows target to that builder,
  and never to a Linux-only builder.
- A unit test: the cloud worker prompt installs nothing that the target's
  settings file does not name.
