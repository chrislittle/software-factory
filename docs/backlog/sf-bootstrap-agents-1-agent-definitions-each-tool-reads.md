# SF-BOOTSTRAP-AGENTS-1: the agent definitions the bootstrap writes are the ones each tool reads

**OPEN.** Filed 2026-11-28 by SF-BOOTSTRAP-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 25 | **SF-BOOTSTRAP-AGENTS-1** | **The bootstrap writes agent definitions for GitHub Copilot CLI at a path no probe has measured** |

## What it is

SF-BOOTSTRAP-1 writes one builder, one reviewer and one security reviewer
definition for the work types that are on:

- for Claude Code, `.claude/agents/factory-<role>.md`, the same form as the
  factory's own `.claude/agents/`;
- for GitHub Copilot CLI, `.github/agents/factory-<role>.agent.md`. Where
  Copilot CLI reads a custom agent, and in what form, is not verified.

The definitions are short and general: they point at the target's own rules
files. The Copilot coding agent gets no definition yet; what it reads (for
example a repository instructions file) is not verified. The factory's own
skills (review-rules, review-traps) are not copied into the target.

## What it must prove

- From the GitHub Copilot CLI documentation (page and date) or a sandbox
  run: the path and form of a custom agent; the bootstrap writes that.
- What the Copilot coding agent reads, with its source; the bootstrap writes
  it when that type is on.
- Whether the target needs the review rules as a skill, and the bake-off
  (SF-REVIEW-BAKEOFF-1) result with the definitions the bootstrap writes.
