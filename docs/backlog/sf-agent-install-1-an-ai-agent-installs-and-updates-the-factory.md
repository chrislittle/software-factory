# SF-AGENT-INSTALL-1: an AI agent installs and updates the factory from a prompt in the guide

**OPEN.** Filed 2026-12-03 from an owner question. Kind: design, documents and tools.

> **Open board** | Open work | 4 | **SF-AGENT-INSTALL-1** | **The install and update guides are written for a person who runs commands, but an AI agent will usually do the install** |

## What it is

The owner said on 2026-12-03: "the way the guides are written sort of infer
someone installing factory manual. nowadays with claude or GHCP its likely an
AI agent would boostrap a repo, update software factory etc. how are you
designing for that including prompts in the install guide etc?"

The README's Install and Update sections and the user guide give a person
PowerShell commands to run. The owner is not a developer. The usual way will
be an owner who asks Claude Code or GitHub Copilot to do it.

## What it must prove

- docs/design.md says how an agent installs, updates and removes the
  factory. It covers what the agent reads first, what it may do by itself,
  and what it must ask the owner (for example spend, a GitHub App, a
  secret). Every step the agent takes is a tool of the factory with a
  plan-only mode, so the agent shows the plan before it changes anything.
- One agent guide in the repository, read by both Claude Code and GitHub
  Copilot (an AGENTS.md section or a skill, by the AGENTS.md rule that no
  rule lives in a file only one tool reads). It covers bootstrap of a new
  repository, bootstrap of an existing one, update to a new version
  (SF-FACTORY-EVOLVE-1), and a health check (`Test-SfFactoryReady`).
- The README's Install and Update sections start with a prompt the owner
  copies into Claude Code or GitHub Copilot, one for each task. The manual
  commands stay below, for a person who wants them.
- Each prompt is tested in the sandbox: an agent given only the prompt
  installs or updates `factory-sandbox-new` and ends with
  `Test-SfFactoryReady` showing what is left, with nothing guessed.
- The owner's steps that only the owner can do (make a GitHub App, approve
  spend, make a Claude app task) are listed by the agent as plain
  questions, never done for him.

## Added 2026-12-04 (SF-FACTORY-EVOLVE-1)

Design section 15, "How the factory changes", has a part for this item:
"The hook for an agent that installs or updates". It fixes what the agent
reads first, what it runs, what it does by itself, what it asks the owner
and how it ends. The update itself is an update job
(SF-FACTORY-UPDATE-JOB-1), and the question to the owner is
SF-FACTORY-VERSION-QUESTION-1. This item writes the prompts and the one
agent guide on those points. The README section "Update the factory" has a
"Coming" line that links this item: put the update prompt above its
"Today" part.
