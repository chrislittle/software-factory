# SF-CHANGELOG-WATCH-RUN-1: the first run of the weekly release notes check, after the owner sets its secret

**OPEN.** Filed 2026-12-17 by SF-CHANGELOG-WATCH-1. Kind: a run, after the merge of SF-CHANGELOG-WATCH-1.

> **Open board** | Open work | 142 | **SF-CHANGELOG-WATCH-RUN-1** | **The weekly release notes check has not run yet: one run by hand after the merge** |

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
- A second run on the same day finds no new entry: it writes nothing on the
  issue, and the agent job is skipped.
