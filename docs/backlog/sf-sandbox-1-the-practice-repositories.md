# SF-SANDBOX-1: the sandbox repositories exist, so every part is proven before it touches a real repository

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: setup.

> **Open board** | Stage 1: pieces | 21 | **SF-SANDBOX-1** | **No sandbox exists yet, so no part of the factory can be proven** |

## What it is

Design section 10. Three private repositories:

- `factory-sandbox`: a small practice project - a few PowerShell functions with
  Pester tests, a CI on GitHub-hosted runners that ends in a job named
  `CI result` (a minute or two a run), and about 20 made-up items in the
  factory's item format (`docs/backlog`, one file per item, board lines).
- `factory-sandbox-public`: plays the public repository, for the release
  across two repositories (SF-RELEASE-FLOW-1).
- `factory-sandbox-new`: an empty repository, to prove the bootstrap into a
  new project (SF-BOOTSTRAP-1). It exists, private and empty; the owner
  approved it on 2026-11-29.

Its own GitHub App and routines come with the probes that need them
(SF-ROUTINE-PROBES-1). Creating a repository or a GitHub App is an account
action: the owner does it, or approves it in the conversation.

## What it must prove

- All three repositories exist, private, with the owner's account only.
  `factory-sandbox-new` stays empty until the bootstrap runs on it.
- `factory-sandbox` CI passes on `main`, and its last job is named exactly
  `CI result`, which passes only when every other job passed (proven with one
  run where a test fails on purpose).
- The 20 items read with the factory's item rules: each has its state, and
  each open item has its board line.
- No real identifier in any of the three repositories (CLAUDE.md hard rule 11).
