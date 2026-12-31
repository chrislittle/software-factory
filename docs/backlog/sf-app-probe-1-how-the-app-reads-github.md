# SF-APP-PROBE-1: the app reads GitHub itself, by a way that is measured

**OPEN.** Filed 2026-11-29 by SF-APP-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 73 | **SF-APP-PROBE-1** | **The app reads only a snapshot file; it cannot read GitHub itself yet** |

## What it is

Design section 11: the app reads GitHub and the coordinator. SF-APP-1 built
the app with one data interface (`src/app/external/data.js`) and two
sources. The snapshot source reads a file that `tools/Export-SfAppSnapshot.ps1`
writes. The live source answers Not known for everything, with the reason
"The app cannot read GitHub yet. SF-APP-PROBE-1 proves how."

How an installed Claude desktop artifact reads GitHub is not verified. The
ways to measure, each in `factory-sandbox`:

1. A connector the artifact can call, through the artifact's runtime
   capabilities.
2. `gh` on the owner's PC, through a permission of the Claude desktop app.
3. A snapshot that the coordinator publishes at each step, which the app
   reads (the snapshot source as it is, with a writer that is not on the PC).

The probe measures each way that exists, with the date the documentation was
read (CLAUDE.md hard rule 14), and records what it needs: a sign-in, a token,
a permission prompt, a limit. The owner decides any spend or permission. Then
the live source is built behind the same interface, so no screen changes.

Since 2026-12-31 (SF-APP-DESIGN-A-1), `src/app/external/data.js` has no live
source. It only answered Not known, and the page no longer offers a choice of a
source. This item adds it when a way is measured.

## What it must prove

- Each way is measured in `factory-sandbox`, with the result and its source
  written into this file and into `docs/design.md` section 11.
- The live source, built on the way the owner chooses, passes the same node
  tests as the snapshot source (`tests/js/app-data.test.js`): a failed read is
  Not known with the reason, never an empty list.
- Pointed at `factory-sandbox`, the app shows each job where GitHub says it
  is (design section 10, stages 1 and 4). Then SF-APP-1 closes.
- No token or secret is stored in the page or the repository (AGENTS.md
  section 8).
