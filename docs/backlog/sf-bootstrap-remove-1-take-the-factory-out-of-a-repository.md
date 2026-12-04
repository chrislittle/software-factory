# SF-BOOTSTRAP-REMOVE-1: one command takes the factory out of a repository

**OPEN.** Filed 2026-11-28 by SF-BOOTSTRAP-1. Kind: code.

> **Open board** | Open work | 61 | **SF-BOOTSTRAP-REMOVE-1** | **Nothing takes the factory out of a repository yet** |

## What it is

Design section 13, "Removal": the reverse pull request, and the removal of
the factory labels, each approved by the owner. The target's own files stay
as they are. SF-BOOTSTRAP-1 builds only the way in.

## What it must prove

- Pester tests of the plan: the reverse pull request removes only the files
  the bootstrap added, and only the `CI result` job it added (a job the
  target already had stays); the labels it removes are only the factory
  labels; it removes no label still on an open issue without saying so.
- The owner's approval comes from a parameter, never a keyboard prompt.
- In `factory-sandbox-new`: a removal, then a bootstrap again, leaves the
  same result as the first bootstrap.

## Added 2026-12-04 (SF-AGENT-INSTALL-1)

Design section 16: an AI agent does the install, the update and the health
check from a prompt, and it runs only tools that have a plan-only mode. It
does not remove the factory, because no tool does. This item also adds:

- a plan-only mode to the removal command;
- the task "Remove the factory" to `docs/agent-guide.md`;
- its prompt to the README and the user guide, with the test of the prompts
  (`tests/unit/ReadmeQuickStart.Tests.ps1`).
