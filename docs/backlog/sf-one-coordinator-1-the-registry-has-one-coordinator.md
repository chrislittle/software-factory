# SF-ONE-COORDINATOR-1: the bootstrap and the app allow only one coordinator that is on

**OPEN.** Filed 2026-11-29 by SF-ACTIONS-HOST-1. Kind: code.

> **Open board** | Stage 1: pieces | 88 | **SF-ONE-COORDINATOR-1** | **Two coordinators on at once stop every coordinator run, and only the run's own line says why** |

## What it is

SF-ACTIONS-HOST-1 made the coordinator run check the registry before it
writes (design section 14.5): a run with no lock goes on only when the
GitHub Actions coordinator is the one coordinator that is on, and a run with
the comment lock does nothing while the GitHub Actions coordinator is on.

The role check of the bootstrap and of the app (`Test-SfRegistryRoles`)
still accepts a registry with two coordinators on, for example the routine
and the GitHub Actions workflow. Then every coordinator run does nothing.
The owner sees that only in a routine's report or a workflow run's log, not
in the app or on a job ticket.

- The role check names a registry with more than one usable coordinator as
  a problem, with the names of both, and the bootstrap stops.
- The app shows the same problem in Problems.
- A change of host has an order (design section 14.5): stop the routine,
  wait until its last run ends, then set the GitHub Actions coordinator on.
  The check runs when a run starts, so a routine run that started before
  the change keeps its comment lock and acts, while a GitHub Actions run
  takes no lock. Your actions, and the app's host change, say that order.

SF-ACTIONS-BOOTSTRAP-1 (2026-11-29) did part of this: a registry the
bootstrap writes has at most one coordinator on, the bootstrap stops when the
owner names two, Your actions names two coordinators that are on in a
target's own registry, and `Test-SfFactoryReady` says Missing for them. The
role check, the app's Problems line and the order of a host change are still
open here.

## What it must prove

- Pester tests of the role check with one, two and no usable coordinators,
  each with a mutation check.
- A node test of the app's Problems line for two coordinators, held to the
  same fixture as the PowerShell test.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 5 (should fix): a coordinator that stops tells nobody (`Invoke-SfCoordinatorRun.ps1:59-80,118-131`); the GitHub Actions host has no schedule (`factory-coordinator.yml:13-30`).
