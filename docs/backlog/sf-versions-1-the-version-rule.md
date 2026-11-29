# SF-VERSIONS-1: every open item has a target version, and no version goes past its limits

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: code.

> **Open board** | Stage 2: flows | 40 | **SF-VERSIONS-1** | **Items have no target version yet, so a release cannot be planned or held to its limits** |

## What it is

Design section 8. Every OPEN item of the target has a `> **Version** | x.y.z |`
line, proposed by the decider with a reason and approved by the owner. The kind
(patch, minor, major, none), Must or May, and the limits for each version
(Must items, items that owe a paid lab test, items that need a security pass,
Must items in one area). Overflow goes to the next version of the same kind,
in priority order, and intake says why. Major is never proposed. The limits
come from the settings file (SF-SETTINGS-1).

## What it must prove

- One Pester test for each kind rule and each limit, and a mutation for each
  limit.
- Overflow goes to the next version of the same kind, in priority order.
- A May item not done at the Release press moves to the next version by
  itself.
- The first pass over a copy of the target's open items gives a chain of
  versions with none past its limits; the owner approves it as one table
  before any version line goes in.
- In the sandbox: a version fills and overflows (design section 10, stage 2).
