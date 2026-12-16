# SF-BOOTSTRAP-ROUTINE-1: the bootstrap reads whether a Claude routine can reach the target

**OPEN.** Filed 2026-11-28 by SF-BOOTSTRAP-1. Kind: probe.

> **Open board** | Stage 1: pieces | 23 | **SF-BOOTSTRAP-ROUTINE-1** | **The bootstrap cannot yet say whether a Claude routine can reach the target** |

## What it is

Design section 13, step 2: the bootstrap asks whether a Claude routine can
reach the target. SF-BOOTSTRAP-1 does not read it: it sets the Claude choices
on when Claude Code is on the PC, and Your actions asks the owner to install
the Claude GitHub App and approve the routine's connection to GitHub.

The Claude Code documentation (https://code.claude.com/docs/en/github-actions,
read 2026-11-28) installs the Claude GitHub App with `/install-github-app` or
at https://github.com/apps/claude. It does not say how a program reads that
the App is installed on one repository, or that a routine's connection
reaches it.

## What it must prove

- A probe in `factory-sandbox-new`: which read (for example the installations
  the owner's account can see, through the REST interface) tells "a routine
  can reach this repository" from "it cannot", before and after the owner
  installs the Claude GitHub App. Each fact with its source and date.
- Then a boundary function and a test, and the bootstrap's Claude choices
  read it: Not known when the read fails.
