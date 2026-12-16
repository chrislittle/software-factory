# SF-OUTSIDE-FINDINGS-1: three issues from another session are recorded as work items

**DONE 2026-12-16.** PR: docs/sf-outside-findings-1-three-issues-recorded.

> **Open board** | Closed since this list was last checked | 1 | **SF-OUTSIDE-FINDINGS-1** | 2026-12-16. **Issues 126, 127 and 128 are now work items and notes in the backlog, and the issues are closed.** |

## What it is

On 2026-12-15 and 2026-12-16, the session of another project filed three
issues in this repository: 126 (a Windows builder-only runner), 127 (a
failed CI run goes back to the Copilot cloud agent with no owner click)
and 128 (three models measured on one task, and a review by two model
families). Pending work lives only in `docs/backlog/` (AGENTS.md section
3), so each issue becomes items or notes here, and the issues close.

## Done (2026-12-16)

Each claim of the issues was checked against `docs/design.md` and the
backlog before it was recorded.

- Issue 126: new item SF-WINDOWS-BUILDER-RUNNER-1, in Stage 1. The owner
  decided on 2026-12-16 that the factory must support a target that needs
  Windows, because that target is the reason the factory is built. The
  item names no target.
- Issue 127: new item SF-COPILOT-FIX-ROUND-1, in Stage 2. Design section 5
  already sends a failed CI run back to the builder; the gap is the
  Copilot cloud agent's second session (SF-WORKER-START-GITHUB-1) and the
  approval click (SF-COPILOT-CI-APPROVAL-1). The limit stays in
  SF-CI-FAIL-LIMIT-1, with a note.
- Issue 128: the scores and times go into SF-REVIEW-BAKEOFF-1, with what
  they do not prove. The model at assignment goes into SF-MODEL-CHOICE-1
  and SF-WORKER-START-GITHUB-1. The two-family review goes into
  SF-GAMING-ROUTE-1. The approval click goes into SF-COPILOT-CI-APPROVAL-1.
  The silent wait for a missing runner goes into SF-COPILOT-RUNNER-PROBE-1.
  The Claude cloud session that fails at start becomes the new item
  SF-READY-CLAUDE-APP-1.
- Each fact measured outside the sandbox says so, with the issue as its
  source.

Checks: documents only, so no independent review (AGENTS.md section 5).
The ledger, source hygiene and no-live-identifier tests ran on the branch.
