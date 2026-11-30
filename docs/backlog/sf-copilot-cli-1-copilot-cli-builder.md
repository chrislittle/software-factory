# SF-COPILOT-CLI-1: GitHub Copilot CLI on the PC builds a job to a branch

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe.

> **Open board** | Stage 1: pieces | 25 | **SF-COPILOT-CLI-1** | **Only one kind of builder can work on the PC today** |

## What it is

Design section 7: "GitHub Copilot CLI builder on the PC (to be proven)". It
runs in its own git worktree, pulls jobs while the PC is on, and shares the PC
limit of 4 builders (at most 2 full suites at once) with the Claude Code
builder.

## What it must prove

- Copilot CLI builds one `factory-sandbox` job to a branch that passes the same
  review and CI.
- The model it used, measured, written here.
- It holds the shared PC limit: with 4 PC builders running, it takes no job.
- How the two PC builders split work while both are on is decided here, and
  `docs/design.md` section 7 says the decision.

## Results so far

Measured on the owner's PC on 2026-11-29 (UTC) with GitHub Copilot CLI 1.0.117,
signed in to the owner's Copilot Business seat.

| What | Result | Evidence |
|---|---|---|
| Copilot CLI builds one `factory-sandbox` job to a branch | PASS | Job ticket issue 13 (SB-WORDCOUNT-PIPELINE-1), in its own git worktree, with `copilot -p <brief> --allow-all-tools --deny-tool 'shell(git push)' --deny-tool 'shell(gh)' --deny-tool 'shell(curl)'`. It wrote the test first and showed it failing, changed the function, ran the full suite (119 passed, analyzer clean), closed the item file and made one commit. It pushed nothing and called no GitHub service. 11 minutes. |
| The same review | PASS | Independent review (sf-reviewer): SHIP, 0 must fix, 0 should fix; both of the reviewer's mutations were caught; the full suite passed again (119). |
| The same CI | PASS | Pull request 14: `CI result` success on both runs (push and pull request) at the head commit 7d8819f; merged at that commit; issue 13 closed by `Closes #13`. |
| The model it used | measured | The model is fixed by an administrator setting of the organization to GPT-6.1 Sol (checked 2026-11-28, session brief); the run cannot choose another. |
| What it cost | measured | 12.83 AI credits for the run (Copilot CLI's own summary line), from the organization's credits. |
| It holds the shared PC limit | to prove | Needs the coordinator to start PC builders (SF-COORDINATOR-1); the routing rule itself is in SF-REGISTRY-1. |
| How the two PC builders split work | to decide | Decided when the coordinator starts PC builders; design section 7 says it then. |

**Measured on the way.** The commit carries a co-author line that Copilot
CLI adds by itself. A test that waits for a mandatory parameter can hang a
reviewer's interactive PowerShell; the sandbox runner should start Pester with
no interactive input (to file in the sandbox).

## The scripts (2026-11-30, SF-WORKTYPE-SCRIPTS-1)

The start, status and stop scripts of the Copilot CLI builder on the PC are
part of SF-WORKER-START-PC-1, on the contract of design section 7 (How a
worker starts). The PC is not a default place since 2026-11-30
(SF-PC-WORKERS-DECISION-1), so that item is optional.
