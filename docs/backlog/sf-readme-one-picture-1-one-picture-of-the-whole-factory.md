# SF-README-ONE-PICTURE-1: one clear picture shows the whole factory, with the three loops

**OPEN.** Filed 2026-12-03 from owner feedback on SF-README-LOOPS-1. Kind: documents and pictures.

> **Open board** | Open work | 1 | **SF-README-ONE-PICTURE-1** | **The README shows How a job moves and The three loops as two pictures, and the loops picture has too many arrows to read** |

## What it is

SF-README-LOOPS-1 added a three-loops picture beside the older "How a job
moves" picture. The owner said on 2026-12-03: "its a full visual of the
entire thing. not 2 things. also there are way too many arrows going all
over they look terrible. you could easily make this better with 3 loops each
intersecting or something better."

A job's path (intake, build, review, CI, merge) and the three loops (inner,
outer, memory, with the seam) are one system. Two pictures make the owner
join them in his head.

## What it must prove

- One picture replaces both, in the README, docs/design.md and the user
  guide, in light and dark files.
- The three loops are drawn as three rings that meet: the inner loop, the
  outer loop and the memory loop. The seam and the merge sit where the
  inner and outer rings meet, and the rule files sit where the memory ring
  meets the other two. Each job step is placed on its ring.
- The queue keeps what "How a job moves" shows today: intake by the decider.
  It adds the decider's priority and difficulty and the split into the Claude
  path and the GitHub Copilot path (SF-QUEUE-AGENT-1).
- No more than one arrow on each ring shows its direction. No arrow crosses
  another arrow.
- The built, built-not-proven and not-built marks of design section 3b
  stay on each part. The owner and the three decisions sit above it.
- The desc equals the alt text, as `ReadmeQuickStart.Tests.ps1` checks.
- The owner sees a rendered draft (a PNG) in the conversation before the
  pull request opens.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

The design that the queue part of the picture shows is now written: the
priority in design section 4b, the difficulty and the two paths in design
section 7, and the decider's steps in design section 6. SF-QUEUE-AGENT-1
drew no picture. The picture marks these three parts as not built, with
their items: SF-PRIORITY-DECIDER-1, SF-DIFFICULTY-1 and SF-ROUTE-PATHS-1.
