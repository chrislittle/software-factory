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

## Results so far

All runs in `factory-sandbox`, 2026-11-29 (UTC). Event times come from the
issue's events list on GitHub, run start times from the routine run list,
and comment times from GitHub's comment records. The runs were with routines made through the
claude.ai routine interface on the owner's account: model Claude Sonnet 5.5,
the "Default" cloud environment, tools Bash, Read, Glob and Grep, and no
connectors.

**Measured on the way: a new routine gets the account's connectors unless it
asks for none.** A routine made with no connector list got every connector of
the account (documents, mail, and others). The factory must make every
routine with `clear_mcp_connections: true`; the second routine made that way
had none. A routine that can read the owner's mail or files has no place in
the factory.

**Measured: the event a routine receives names the event and the issue or
pull request number, but not the label.** So the coordinator reads the labels
fresh from GitHub on every run (design rule 3 says so already).

| Probe | Result | How it was measured |
|---|---|---|
| 1. A label event wakes the routine | PASS | A label added to issue 3 at 01:11:21; the routine's own clock read 01:11:29 and commented at 01:11:35. |
| 1. A pull request event wakes the routine | PASS | Pull request 4 opened at 01:11:29; the routine commented at 01:11:42 with the head commit. |
| 2. The label the last CI job adds wakes the routine | PASS | A workflow job added a label with its own job token (`github-actions[bot]`) at 01:12:51; the routine commented at 01:13:03. |
| 3. GitHub merges at a named commit and refuses when the head moved | PASS | With the owner's token, not yet the GitHub App, through the REST interface (`PUT /pulls/<n>/merge` with `sha`): pull request 6, whose head moved after the commit was named, got HTTP 409 "Head branch was modified"; pull request 5 at its named commit merged (HTTP 200). |
| 3. The routine makes the merge call | FAIL with default settings | The routine found both pull requests, but Claude Code's auto mode classifier refused the merge call ("Destructive or Unwanted Actions") before it reached GitHub. The routine sent the owner a notification. |
| 4a. A lock made of a git reference | FAIL from a routine | GitHub creates a reference only when none exists (two creates at one moment from the PC: one 201, one 422), but the routine's cloud proxy refuses the write: HTTP 403 "Write access to this GitHub API path is not permitted through this proxy". |
| 4b. Two events at once act once, with a lock made of comments | PASS | Two labels in one call made two events and two runs (01:33:44). Each posted a claim comment on lock issue 9 (ids 7248866297 and 7248866339), waited 10 s and read the claims back; the lowest id took the lock, the other wrote "the lock was held, nothing done". The release followed 30 s later. |
| 5. The hourly run picks up a missed event | PASS | The event routine was paused, then issue 7 got a label at 01:30:20, so no event reached any routine. The hourly routine (cron `41 * * * *`) found the issue by its label and commented at 01:41:38. |
| 6. One version of 15 items stays inside the run limits | not yet run | It needs the real coordinator: every label the coordinator writes is itself an event that starts a run. It is measured on the first batch in SF-FLOWS-1, and its result is written here. |

**Measured on the way: one event is one run, and runs overlap.** Four label
events on issue 8 started four runs; the run list shows all four created
between 01:31:12 and 01:31:13, and their own clocks read 01:31:22 to
01:31:24 when they acted.
Claude Code adds a footer ("Generated by Claude Code") to every comment it
posts, so the lock reads only the first line of each comment.

**The lock the coordinator uses (from probe 4b; design section 5 holds the
rule).** It was measured once, with two runs. The review of these results
found what the first version left out: count only the coordinator's own
comments (anybody can comment on a public repository), read every page,
take over a stale claim, and let the winner run the step table until it
answers "wait" before it releases, so no event is lost. SF-COORDINATOR-1
builds it. One lock issue for each
target. A run that wants to act on job N posts `claim job N token <random>`,
waits 10 seconds, and reads the comments of the lock issue. After the last
`release job N`, the claim for job N with the lowest comment id wins; every
other run does nothing for that job. The winner posts `release job N` when
its step ends. Who won is decided by tested code from the comments, never by
a model. A claim with no release after a time limit is stale; that limit and
its test belong to SF-COORDINATOR-1.

**What probe 3 means.** The merge rule itself works on GitHub. Who makes the
call is open, and by the pass rule above the coordinator is not settled until
the owner decides. Changing a Claude safety setting is the owner's decision
(docs/owner-actions.md). The ways (design section 5):

1. The owner allows the one merge call in the coordinator routine's auto mode
   settings; then probe 3 runs again.
2. The factory's GitHub App makes the merge from the Azure Functions
   coordinator (SF-FUNCTION-FALLBACK-1), which needs the owner's go.
3. The owner runs the factory's merge command on a PC; it runs the guard and
   merges at the commit the guard named.

Every way runs the guard again on the head at merge time, and the merge call
carries that commit id.

The other coordinator work (waking, reading, labels, comments, the step table)
does not depend on this answer.
