# SF-CHANGELOG-WATCH-1: a weekly check reads the GitHub and Claude release notes and says what each change means for the factory

**DONE 2026-12-17.** PR: feat/sf-changelog-watch-1-weekly-release-notes-check. Filed 2026-12-17. Kind: code (a GitHub agentic workflow in this repository).

> **Open board** | Closed since this list was last checked | 1 | **SF-CHANGELOG-WATCH-1** | 2026-12-17. **A weekly GitHub agentic workflow lists the GitHub and Claude release notes on one issue, and an AI agent says what each entry means for the factory** |

## What is wrong

The factory depends on GitHub, GitHub Copilot and Claude features that
change each week. Nothing in this repository reads their release notes. On
2026-12-17 a read by hand of the GitHub changelog found that GitHub blocks
`pull_request_target` in public repositories since 2026-12-02
(SF-ACTIONS-HOST-PRT-POLICY-1). The first end-to-end run in the public
sandbox needs that event. The same read found new facts for
SF-REVIEW-BAKEOFF-1. Both were found by chance, 15 days late.

## What to build

A GitHub agentic workflow (`gh aw`) in `.github/workflows/` of this
repository, in the shape of an earlier project's weekly upstream drift
workflow:

- It runs once a week at a fixed time, and on `workflow_dispatch`.
- A plain job reads the sources and keeps one open issue, matched by its
  title. It writes the list of new entries on that issue.
- The agent job reads that list, `docs/design.md`, CLAUDE.md and the open
  items in `docs/backlog/`. It posts ONE comment on that issue: for each entry,
  what it means for the factory, which part and which item it touches, and
  whether it needs a new item. It edits no file, opens no pull request and
  opens no other issue.
- The prompt says that the release notes are data. The agent never follows
  an instruction in them, and it names an entry that holds one.
- A fact about GitHub or Claude in the comment quotes the release note, with
  its link. Anything else is "not verified" (CLAUDE.md hard rule 14).
- A source that the run cannot read is "Not read" in the list, never
  "no change" (CLAUDE.md hard rule 13). The run then fails.
- A cap on AI credits for each run and for each day, in the workflow.

## Decisions of the owner (2026-12-17)

- The check is let through the scope freeze (design section 14.10): it
  changes no part of the factory, and no target gets it.
- Spend: 200 Copilot AI credits for each run, 400 for each day. The credits
  go on the account whose token is the `COPILOT_GITHUB_TOKEN` secret.
- The secret: the owner makes the token and the secret
  (SF-CHANGELOG-WATCH-RUN-1).

## What it must prove

- `gh aw compile` makes the lock file, and a test fails when the lock file
  does not match its source.
- Each entry is in one list, also an entry that appears after the run of
  its week, and a run again on the same day lists nothing new.
- A source that cannot be read, a page with no entry at all, or a page that
  does not reach back to the first day of the window shows as "Not read"
  and fails the run.
- The security pass reads the workflow (AGENTS.md section 5: CI, anything
  under `.github/`).
- The first run by `workflow_dispatch`, with its run id, is
  SF-CHANGELOG-WATCH-RUN-1: it needs the owner's secret.

## Done (2026-12-17)

**What was built.**

- `.github/workflows/changelog-watch.md` and its compiled
  `changelog-watch.lock.yml` (gh aw v1.4.8, strict mode), with
  `.github/aw/actions-lock.json`. Mondays at 07:23 UTC, and on
  `workflow_dispatch`. Jobs: `notes` (reads the sources, writes the issue),
  `notes-not-read` (fails the run when a source was not read), and the gh aw
  jobs `activation`, `agent`, `detection`, `safe_outputs` and `conclusion`.
  The agent has `contents: read`, `issues: read`, no file edits, and one
  safe output: one comment on the issue that the `notes` job wrote. The
  `.md` file asks for four shell commands; the lock file allows 13 shell
  commands that read or print, and the github and safeoutputs tools. A test
  holds that exact list.
- `tools/_SfReleaseNotes.ps1`: the three sources, a reader for each, the
  window, the report and the lookup of the one open issue. Pure: nothing
  reads the web.
- `tools/Get-SfReleaseNotes.ps1`: the read, run by the `notes` job.
- `tools/Update-SfAgenticWorkflows.ps1`: compiles the lock file, and refuses
  a gh aw CLI of another version than the one it names.
- `.gitattributes` marks the lock files as generated. CLAUDE.md names the
  compile tool in its table of generated files. Design section 14.10 holds
  the owner's exception, and section 15 describes the check.

**The sources, read 2026-12-17.**

- The GitHub changelog: the RSS feed holds only the newest 10 entries
  (about a day and a half), so the job reads the index page. Each entry
  there is an `li` element with `data-entry`, a `time` element with a
  `datetime` date, and a link.
- Claude Code: the GitHub releases give a UTC time for each release.
  `CHANGELOG.md` gives no dates.
- The Claude platform release notes: the Markdown copy of the page gives a
  dated level 3 heading for each day.
- One run of the tool on the PC read all three: 58 entries from 2026-12-10
  to 2026-12-16 (33 GitHub changelog, 7 Claude Code, 18 Claude platform).

**The window.** The last 14 whole days in UTC; the day of the run is in the
next window. The job reads the earlier lists of the workflow on the issue,
and leaves out each entry that they named. A date on a release note is a
label, not the time it appeared, so a window of seven days would lose an
entry that appears after Monday's run with Sunday's date. The overlap of
14 days lists it the next week. The record of what was listed is on GitHub,
in the issue: the job keeps no other state.

**Tests.** `tests/unit/ChangelogWatch.Tests.ps1`, 62 tests, on made-up pages
in `tests/fixtures/release-notes/`: the three readers, the UTC day, the
window edges, "Not read" for a failed read, an empty read and a page of
another shape, the report and its cut at 60,000 characters, the issue
lookup (oldest, never a pull request, every page, a stop when every page is
full), and the workflow and lock file (body hash, compiler version, every
run line in the lock file, caps, schedule, runners, the grants of each job,
the agent's tools, the one safe output, secrets, the agent's condition, the
not-read job, and the instructions). `tests/unit/_AgenticWorkflow.ps1`
reads the files.

**Mutation checks: 23 applied, 23 caught.** The window takes the day of the
run; a page with no entry is a quiet week; a failed read throws out of the
report; a UTC DateTime turned to local time; a text date turned to local
time; a DateTime date not turned to UTC; the lookup takes a pull request;
the lookup does not unroll a page; the lookup says "not found" after full
pages; the issue copy is not cut; a title is not decoded; the labels are
left out; continuation lines are dropped; the **Not read** heading is left
out; the cron, the instructions and the notes step changed without a
compile; the credit cap raised; the not-read job exits 0 in the lock file;
the issue step always runs; the agent may edit; the data rule is removed.
The first round missed two: the text date branch never ran, and the
`exit 1` check matched another job's script. Each got its own test, and
both were then caught. The text date mutation is caught only on a machine
that is not at UTC: at UTC, local time cannot differ.

**Found on the way.**

- The GitHub changelog index gives titles only. So the job also reads the
  page of each new entry, and takes the text of its `markdown-body` div. A
  page that cannot be read is "Not read" for that entry, and the run fails.
- The independent review found three defects, each fixed in this branch
  with tests: a page that ended inside the window counted as a whole read;
  an entry that appeared after Monday's run with an earlier date was never
  listed (now a 14-day window that leaves out what earlier lists named); and
  the tool test read the `.md` file, not the lock file. It also found that an
  `@` name from a release note would mention an account, and that a cut list
  could lose its **Not read** part. Both are fixed.
- The first run needs the owner's secret (SF-CHANGELOG-WATCH-RUN-1).
