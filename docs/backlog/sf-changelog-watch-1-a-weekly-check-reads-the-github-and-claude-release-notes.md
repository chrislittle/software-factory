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
  The 200 are split: 175 for the agent, 25 for threat detection.
- The secret: the owner makes the token and the secret
  (SF-CHANGELOG-WATCH-RUN-1).

## What it must prove

- `gh aw compile` makes the lock file, and a test fails when the lock file
  does not match its source.
- Each entry is in one evaluated list, also an entry that appears after the
  run of its week, and a run again after an evaluated run lists nothing new.
- A source that cannot be read, a page with no entry at all, or a page that
  does not reach back to the first day of the window shows as "Not read"
  and fails the run.
- The security pass reads the workflow (AGENTS.md section 5: CI, anything
  under `.github/`).
- The first run by `workflow_dispatch`, with its run id, is
  SF-CHANGELOG-WATCH-RUN-1.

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
next window. A date on a release note is a label, not the time it appeared,
so a window of seven days would lose an entry that appears after Monday's
run with Sunday's date. The overlap of 14 days lists it the next week. The
job reads the earlier lists of the workflow on the issue, and leaves out
each entry that an evaluated list named: a list with the agent's comment
for the same two days after it and before the next list. A list that the agent did not evaluate hides
nothing. The record is on GitHub, in the issue: the job keeps no other
state.

**Each entry has one key:** its date, its title and its link, as its line in
the list starts. A Claude platform bullet has the link of the page with its
day and a hash of its text, so two bullets of one day have two keys. A
bracket or a space in a link is encoded, and a line break in a title is a
space, so each key reads back as it was written. A changed title is a new
key: the entry is listed again.

**A long list** is split into posts of under 60,000 characters, each with
the head line, so no key is lost to a cut. The full list, with the text of
each entry, goes to the agent as an artifact.

**The caps.** 175 AI credits for the agent and 25 for threat detection: 200
for each run, as the owner set. Without its own cap, gh aw gives threat
detection 400 of its own.

**Tests.** `tests/unit/ChangelogWatch.Tests.ps1`, 97 tests, on made-up pages
in `tests/fixtures/release-notes/`: the readers (index, entry page, Claude
Code releases, Claude platform), the UTC day, the window edges, "Not read"
for a failed read, an empty read, a page of another shape, an index entry
of another shape, a page that does not reach the first day and an entry
page that fails; the keys and their read back; the evaluated lists; the
split list; the issue lookup and the read of the earlier lists; the tool
itself, run end to end in a child PowerShell with fake web reads; and the
workflow and lock file (body hash, compiler version, every run line, caps,
schedule, runners, the grants of each job, the agent's exact tool list, the
one safe output, secrets, the agent's condition, the not-read job, and the
instructions). `tests/unit/_AgenticWorkflow.ps1` reads the files.

**Mutation checks: 58 applied, 58 caught.** The first
round (23): the window takes the day of the run; a page with no entry is a
quiet week; a failed read throws out of the report; a UTC DateTime, a text
date and a DateTime date not turned to UTC; the lookup takes a pull
request, does not unroll a page, says "not found" after full pages; a title
is not decoded; the labels are left out; continuation lines are dropped;
the **Not read** heading is left out; the cron, the instructions and the
notes step changed without a compile; the credit cap raised; the not-read
job exits 0; the issue step always runs; the agent may edit; the data rule
is removed. The first try missed two (the text date branch never ran; the
`exit 1` check matched another job); each got its own test. The text date
mutation is caught only on a machine that is not at UTC. Review fixes (7):
no reach-back check; the reach-back allows the first day; listed entries
not left out; posts of anyone read; mentions not protected; **Not read**
after the lists; one more shell command in the lock file. Second review
fixes (11): the tool does not pass the keys; the tool reads no issue; the
tool goes on without its token; the issue read skips comments; no stop
after full pages; any bot post counts as a list; a line break kept in the
key; a failed entry stays in its list; a failed entry's title not
protected; entry pages not read; an entry page of another shape gives no
text. GPT review fixes (10): an unreadable index entry skipped; a platform
link without its hash; brackets in a link not encoded; an unevaluated list
hides its entries; a person marks a list evaluated; a long list in one
post; a part without the head line; the retry note left out; the cap of
threat detection raised in the lock file; the cap of the agent raised in
the lock file. The two lock file mutations escaped at first: each cap is
in the lock file more than once, and the test found the copy that did not
change. The test now reads every copy, and both were then caught. Fourth
review fixes (5): a list of a failed run is not dropped at the next list;
Part 1 of a new list joins the list before it;
a change in spaces gives a new key; a long reason is not cut; a reason is
not one line. The first escaped: no test had a list whose agent failed
before a new list. That test was added, and it was then caught. The fifth
review found that the Part 1 mutation escaped; a test was added, and it was
then caught.

**Reviews.** Five independent reviews, each fixed in this branch:

- The first (Claude, sf-reviewer) found: a page that ended inside the
  window counted as a whole read; an entry that appeared after Monday's run
  with an earlier date was never listed; the tool test read the `.md` file,
  not the lock file; an `@` name from a release note would mention an
  account; a cut list could lose its **Not read** part.
- The second (Claude, sf-reviewer, on the fixes) found: the `@` name of an
  entry whose page failed was not protected; nothing tested how the tool
  reads the earlier lists; a failed entry page was never read again; the
  instructions disagreed on a **Not read** entry; a key could repeat or
  hide an entry; another post of github-actions[bot] could hide an entry;
  the tool went on without its token.
- The third (GPT 6.1 SOL at high effort, through the Copilot CLI, read
  only; 54 AI credits) found: threat detection had its own cap of 400
  outside the owner's 200; an index entry that the reader could not read
  was skipped, so a partial read could look whole; a list posted before a
  failed agent run was taken as done, so its entries were never evaluated;
  a failed read can drop out of the window before the next run; a platform
  bullet with the same first sentence as another got the same key, and a
  bracket in a link broke the key; a cut list lost the keys of its last
  entries; one test checked an old sentence of the instructions.
- The fourth (Claude, sf-reviewer, on the GPT fixes) found: a second list
  of the same day took the agent's comment of the first, so its entries were
  hidden with no evaluation; the retry note was not in plain words; the Done
  section gave no mutation for the GPT fixes. It also found that a change in
  spaces gave a platform bullet a new key, and that a long reason could
  make a post too long. Each is fixed.
- The fifth (Claude, sf-reviewer, on those fixes) found: no test held that
  Part 1 starts a new list, and two texts gave the old rule. Both are fixed.
- The security pass (sf-security-reviewer) found nothing to fix. Its one
  note: the issue lookup took an issue with the title that a person opened.
  Now it takes only an issue that github-actions[bot] opened, with a test
  and two mutations (the filter, and the read of the earlier lists without
  it). A last check found that the first commit of this fix held its
  callers and its test but not the filter: a mutation run before the commit
  had put the old file back. The filter was committed, and the second
  mutation escaped until the test gave the person's issue posts of the
  workflow.

**Found on the way.**

- The GitHub changelog index gives titles only. So the job also reads the
  page of each new entry, and takes the text of its `markdown-body` div.
- A read that fails is "Not read", and the run fails. A run by hand reads
  only the 14 days before its own day, so the list asks for that run the
  same day.
- The first run needs the owner's secret (SF-CHANGELOG-WATCH-RUN-1). The
  secret was set on 2026-12-17.