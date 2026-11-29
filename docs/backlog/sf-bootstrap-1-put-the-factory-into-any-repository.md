# SF-BOOTSTRAP-1: one command puts the factory into any repository, new or existing, with the tools its owner has

**OPEN.** Filed 2026-11-29 by SF-WORDS-1. Kind: code and sandbox run.

> **Open board** | Stage 1: pieces | 2 | **SF-BOOTSTRAP-1** | **The factory cannot yet be put into a repository without hand edits** |

## What it is

Design rule 10 and section 13. The factory is for any project and any set of
tools. `tools/Install-SfFactory.ps1 -Repository <owner>/<name>` reads the
target, reads the tools on the PC it runs on and asks GitHub about the
target, checks that every role has a tool (design section 3a), makes the
missing factory labels, and opens one pull request in the target with
`.factory/settings.json`, `.factory/work-types.json`, the backlog README when
the target has none, the agent definitions for the work types that are on, and
a `CI result` job. It lists the owner's steps in Your actions: the factory's
GitHub App, the Claude GitHub App and the routine connection when a Claude
choice is on, the PC work types, and the import of an existing backlog. It is
safe to run again, never pushes to `main`, never deletes or rewrites the
target's own files, and starts no worker.

It needs the schemas `target-settings` (SF-SETTINGS-1) and `work-types`
(SF-REGISTRY-1).

## What it must prove

- Pester tests of the pure parts with no external call: the plan of what to
  add, from what the target holds (new project, existing project, a second
  run); the tool check (only Claude Code, only GitHub Copilot, both, none);
  the role check (coordinator, decider, a builder, a reviewer, the release
  security scan: each missing role stops the run and is named; a "to prove"
  choice does not count as on unless the owner set it on, and then the
  bootstrap says it is unproven); the `CI result` job added to an existing
  workflow and to none. A mutation for each rule.
- Your actions lists the factory's GitHub App with its exact steps and the
  permissions design section 5 needs, and the coordinator does not merge on
  the target until the App is installed.
- An existing backlog in another format (a set of issues, and a folder of
  files in another format): the bootstrap lists every entry; after the
  owner's approval, one import pull request writes one item file per entry
  in the factory's format, with a link back to the source; intake then sorts
  each. When the backlog is GitHub issues, each original issue becomes the
  job ticket, and no second issue is made. A second run imports nothing
  twice.
- Probes, to prove (design section 13, hard rule 14): how the bootstrap reads
  from GitHub that the Copilot coding agent is on for the target, and that a
  Claude routine can reach the target; the exact steps to install the Claude
  GitHub App and to approve the routine's connection. Each is written here
  with its documentation page and the date read, or the sandbox measurement.
- Into `factory-sandbox` (an existing project): its code, CI and items stay as
  they were, its CI passes on the bootstrap pull request, and the bootstrap
  pull request holds only factory files and the `CI result` job.
- Into `factory-sandbox-new` (an empty repository): the pull request makes a
  working factory layout, and its CI passes.
- A second run on each changes nothing and opens no second pull request.
- A run with only Claude Code, and one with only GitHub Copilot, each set on
  only the work types of that tool. Each run has a tool for every role, or
  stops and says which role has no tool.
- Every later stage of design section 10 runs on the sandbox the bootstrap
  made.