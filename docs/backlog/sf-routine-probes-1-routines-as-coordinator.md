# SF-ROUTINE-PROBES-1: six probes decide whether Claude Code routines can be the coordinator

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe.

> **Open board** | Stage 1: pieces | 20 | **SF-ROUTINE-PROBES-1** | **Nobody knows yet whether routines can wake, merge and lock well enough to be the coordinator** |

## What it is

Design section 5, "Where it runs", and section 10, stage 1. The routines
documentation (read 2026-11-28) leaves several needs unknown: a wake when CI
finishes, a merge from the cloud proxy, two events at once. Each probe runs in
`factory-sandbox` (SF-SANDBOX-1), never in a real repository.

First, the GitHub App made for the sandbox: it merges at a named commit, is
refused when the head moved, and sets labels. If its key is held by the
factory, it stays in Key Vault (AGENTS.md section 8).

## What it must prove

Each probe has a pass test, and its result is written here with the date and
how it was measured:

1. A label event and a pull request event each wake the routine.
2. The label the target's last CI job adds wakes it (the workaround for "no
   trigger when CI finishes").
3. It merges at a named commit, and GitHub refuses the merge when the head
   moved after the checks.
4. Two events at once do not both act on one job.
5. The hourly run picks up an event that was missed.
6. One version of 15 items stays inside the run limits (100 runs an hour per
   account, 30 an hour per routine for API fires, from the documentation;
   GitHub event caps are not published, so they are measured).

All six pass, or the coordinator is the Azure Functions app
(SF-FUNCTION-FALLBACK-1). A probe that fails changes `docs/design.md` before
anything is built on it (design rule 7).
