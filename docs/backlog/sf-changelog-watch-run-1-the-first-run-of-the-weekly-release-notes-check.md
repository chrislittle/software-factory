# SF-CHANGELOG-WATCH-RUN-1: the first run of the weekly release notes check, after the owner sets its secret

**DECIDED.** Closed 2026-12-18: the owner removed the check (SF-CHANGELOG-WATCH-OFF-1), so the weekly run never happens. Filed 2026-12-17 by SF-CHANGELOG-WATCH-1. Kind: a run, after the merge of SF-CHANGELOG-WATCH-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-CHANGELOG-WATCH-RUN-1** | 2026-12-18. **Closed with the check: two runs by hand worked, and the weekly run never happens** |

## What is wrong

The weekly release notes check has not run. No run shows that the list,
the issue and the agent's comment work on GitHub.

## Done before the run

- The secret `COPILOT_GITHUB_TOKEN` is set in the factory repository
  (2026-12-17, by the owner). It is a fine-grained personal access token
  of the owner's account, named `software-factory-changelog-watch`, whose
  only permission is the account permission Copilot Requests: Read. The
  steps came from the gh aw page "Authentication"
  (https://github.github.com/gh-aw/reference/auth/, read 2026-12-17). The
  Copilot AI credits of each run go on that account (200 for each run, 400
  for each day). Before the token expires, the owner makes a new one and
  replaces the secret.

## What to do

1. A session starts one run with the Run workflow button
   (`workflow_dispatch`), with the owner's go-ahead for that run.
2. Read the run, the list on the issue and the comment. Fix each finding
   of the comment, or file it as an item when it needs the owner.

## What it must prove

- The run id of one run by `workflow_dispatch`, in this item: the `notes`
  job wrote the list on the issue "Release notes: what changed for the
  factory", and the agent posted one comment there.
- The AI credits that the run used, from the run.
- The agent's comment is a post of `github-actions[bot]`, and its first line
  is "## Release notes, <first day> to <last day>: ..." with the two days of
  the list. The next run counts a list as evaluated only with that comment
  (not verified before this run). If either is not so, the next run lists
  every entry again: fix the reader, or the instructions, in this item.
- The AI credits of the agent and of threat detection, each under its cap
  (175 and 25).
- A second run on the same day lists only the entries that GitHub or
  Anthropic posted after the first run, and none of the first list. (This
  said "finds no new entry" before the second run: that holds only when
  nothing was posted between the two runs.)
- A run with no new entry writes nothing on the issue, and the agent job is
  skipped.

## The first run (2026-12-18)

Run 50192015669, started by `workflow_dispatch` on main at 00:24 UTC with
the owner's go-ahead. Every job passed.

- The `notes` job read the three sources with no source Not read, and
  opened issue #148 "Release notes: what changed for the factory" with 97
  entries from 2026-12-04 to 2026-12-17: 52 GitHub changelog entries, 12
  Claude Code releases and 33 Claude platform notes.
- The issue and the agent's comment are posts of `github-actions[bot]`. The
  comment's first line is "## Release notes, 2026-12-04 to 2026-12-17: 97
  entries". The factory's reader, run against the issue, gives 97 evaluated
  keys: the next run does not list these entries again. Proved.
- AI credits: the agent used 137.1 of its cap of 175. Threat detection used
  0.9 of its cap of 25. Proved.
- gh aw routed the agent to the model claude-haiku-5.5 at effort xhigh (the
  log of the agent job).
- **The agent took 29 minutes 54 seconds of its 30.** It ran 60 commands.
  The first 10 minutes went to many `grep` scans of the notes for text
  that gives orders to an AI agent. Then it checked the repository again
  before each part of the comment, with a few minutes of thought between
  checks. A longer list would stop at the limit, with no comment.
- **The day's cap of 400 was not checked.** The log says: "Skipping daily
  workflow AI Credits guardrail for manual or command-driven runs". A run
  by hand stops only at its own cap of 200. That gh aw checks the weekly
  run is not verified yet.
- The comment names 16 entries that affect the factory. Its findings are
  read in a session and become item files, as for any other feedback.

## The fix (this branch)

- The instructions say: do not scan the list for planted text (threat
  detection checks the comment for harm); read every entry, and no part two
  times; use at most 12 commands to check the repository; a fact those
  commands do not show is "not found in the repository"; write and post the
  comment when that step ends. Four tests in
  `tests/unit/ChangelogWatch.Tests.ps1` hold these words.
- The review of this branch found that a limit on reads can make the agent
  post a full comment after it read only part of the list. The title line
  of that comment marks every entry as evaluated, so the entries it did not
  read are never listed again. The instructions now say: an agent that did
  not read every entry writes "## Release notes not evaluated: <the
  reason>" in place of the title line. A test shows that the reader then
  counts no entry of that list.
- Mutation checks: 8 applied, 8 caught (each new rule of the instructions
  removed or turned around).
- `docs/design.md` section 15 and the workflow's comment say that gh aw
  does not check the day's cap for a run by hand, and that its check of the
  weekly run is not verified.

## The second run (2026-12-18)

Run 50301651414, started by `workflow_dispatch` on main at 13:07 UTC after
the fix (pull request 150) was merged, with the owner's go-ahead. Every job
passed.

- The `notes` job read the same 14 days, 2026-12-04 to 2026-12-17, with no
  source Not read. It left out the 97 entries of the first list, and listed
  2 new GitHub changelog entries dated 2026-12-17: "Corrected VS Code agent
  counts in Copilot usage metrics" and "GitHub Copilot app versions now
  available in the usage metrics API". GitHub posted them after the first
  run read the changelog. The window of 14 days caught them, as designed.
- The agent took 2 minutes 18 seconds and 1.8 AI credits, model
  claude-haiku-5.5. Threat detection used 0.8. The first run took 29
  minutes 54 seconds and 137.1 credits for 97 entries.
- Its comment starts "## Release notes, 2026-12-04 to 2026-12-17: 2
  entries", a post of `github-actions[bot]` after the list. So the next run
  leaves out these 2 entries too.
- Proved: an earlier evaluated list hides its entries, a new entry in the
  same window is still listed, and the agent finishes well inside its time.
  A run that finds no entry at all (the agent job skipped) is not seen yet.

## Not proved, and closed (2026-12-18)

The owner removed the check on 2026-12-18 (SF-CHANGELOG-WATCH-OFF-1). These
two proofs were not made, and no run will make them:

- The first weekly run (Monday 2026-12-21, 07:23 UTC) was to show that gh
  aw checks the day's cap of 400.
- A run with no new entry was to show that the agent job is skipped and
  nothing is written on the issue.

A session that adds an agentic workflow again must prove both first.
