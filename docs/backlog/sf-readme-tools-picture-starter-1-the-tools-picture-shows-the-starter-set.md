# SF-README-TOOLS-PICTURE-STARTER-1: the README picture of the tools shows the work types that a new install sets on

**OPEN.** Filed 2026-12-16 by SF-WORKTYPE-STARTER-SET-1. Kind: docs (README picture).

> **Open board** | Open work | 140 | **SF-README-TOOLS-PICTURE-STARTER-1** | **The README picture of the tools still shows the PC builder, the PC reviewers and the cloud scheduled task coordinator as what a Claude owner gets** |

## What is wrong

The README picture `docs/images/readme/tools-light.svg` and its dark twin
say, for an owner with Claude Code: the coordinator is a Claude Code cloud
scheduled task, the builders are Claude Code on the PC and the Claude cloud
builder, and the reviewer and the security reviewer are the Claude Code
agents, proven.

Since SF-WORKTYPE-STARTER-SET-1, a new install sets on the starter set
(design section 7, The starter set): the GitHub Actions coordinator, the
decider workflow (not built), the Claude cloud builder, and the Claude cloud
reviewer and security reviewer, both to prove and with no scripts yet. The
Claude reviewers on the PC are to prove and off. The README text says this,
and the picture does not.

## What it must prove

- Both SVG files and their alt text in README.md say the work types of the
  starter set, and the proof value of each.
- `tests/unit/ReadmeQuickStart.Tests.ps1` passes: the alt text is the desc
  text of both files, and each file reads as XML.
