# SF-CHANGELOG-WATCH-SHELL-1: commands that are not on the allow list ran in the release notes agent

**DECIDED.** Closed 2026-12-18 with no probe: the owner removed the check (SF-CHANGELOG-WATCH-OFF-1). A new agentic workflow must do this probe first. Filed 2026-12-18 by SF-CHANGELOG-WATCH-RUN-1. Kind: probe.

> **Open board** | Closed since this list was last checked | 1 | **SF-CHANGELOG-WATCH-SHELL-1** | 2026-12-18. **Closed with the check, not probed: the release notes agent ran sed, cut and cd, which are not on its allow list** |

## What is wrong

The lock file of the weekly release notes check
(`.github/workflows/changelog-watch.lock.yml`) gives the Copilot CLI one
`--allow-tool shell(<command>)` for each allowed command: cat, date, echo,
grep, head, ls, printf, pwd, sort, tail, uniq, wc, yq, and the github and
safeoutputs tools. `tests/unit/ChangelogWatch.Tests.ps1` holds that exact
list.

In the first run (run 50192015669, 2026-12-18), the agent's log shows
commands such as `cd <dir> && sed -n ... | cut ...` and `cd <dir> && ls`
that ran. `sed`, `cut` and `cd` are not on the list. The same run refused
`python3 -c ...` and `awk ...` with "Denied, no one to approve shell
command".

So the Copilot CLI checks some commands of a shell line, and not others.
Which ones it checks is not known. The factory's own Copilot CLI builder
(SF-PC-COPILOT-DENIALS-1) uses the same kind of allow list.

What limits harm today: the agent job has `contents: read` and
`issues: read`; gh aw removes the credentials before the agent starts
("Clean credentials" step); its network goes through the gh aw firewall;
and its only output is one comment through the safe output, which threat
detection checks. None of these is measured for this case.

## Decided (2026-12-18)

The owner removed the release notes check (SF-CHANGELOG-WATCH-OFF-1), so
this probe of its agent is not made. The same question for the factory's
Copilot CLI builder on the PC moved to SF-PC-COPILOT-DENIALS-1, which stays
open. The steps below are kept for a session that adds an agentic workflow
again.

## What to do

1. In factory-sandbox, run a small gh aw workflow with the same tools and an
   agent told to run, one at a time: `sed`, `cd x && sed`, `cat f | cut`,
   `awk`, `python3`, `touch /tmp/x`, and `git push` (expect refused).
2. Read which ran and which were refused. Read the Copilot CLI documentation
   for how `--allow-tool shell(...)` matches a compound command, with the
   date read.
3. Write the rule in docs/design.md section 15, and in the builder section
   if the factory's Copilot CLI builder has the same gap.

## What it must prove

- A table from the sandbox run: each command, and whether it ran.
- If a command that writes or reaches the network ran, a fix in the factory
  (a tighter tool list, or a shell that is off) with a test, or an owner
  decision.
