# AGENTS.md - how to work in this repository

**For any AI coding agent, and the person who drives it.** Read all of it before
you change a file. This repository is worked on by more than one agent, and a
change that ignores these rules costs somebody else a day.

The product is the **Software Factory**: a coordinator, a guard, a step table, a
work-type registry, a version rule, a per-target settings file and a control
panel app. It works the backlog of a target repository with AI workers. The
design is [docs/design.md](docs/design.md).

**An agent that installs, updates or checks the factory for an owner** does not
work on this repository. Its guide is [docs/agent-guide.md](docs/agent-guide.md):
the owner's prompt names that file, so Claude Code and GitHub Copilot read the
same guide (design section 16).

---

## 0. The order of authority

1. **What the owner says** in the conversation or in an issue.
2. **[CLAUDE.md](CLAUDE.md)** - the standing brief, with the hard rules - and
   **the skills** in `.claude/skills/`. Both bind every agent, whatever tool
   it is. Read CLAUDE.md in full before your first change.
3. **[docs/design.md](docs/design.md)** - the design. Do not contradict it;
   propose a change to it first, in the same pull request as the code.
4. **This file** - how work is done: claiming, branching, testing, reviewing,
   writing, and the traps agents have already fallen into.
5. **The existing code.** Match its comment density, naming and idiom.

If two of these disagree, stop and ask. Do not pick one.

### Where a new agent rule goes

In CLAUDE.md when every task needs it, in this file when it is about how work
is done, or in a skill (`.claude/skills/<name>/SKILL.md`, with only `name` and
`description` in its front matter) when it belongs to one area. Never in a file
only one tool reads (`.github/copilot-instructions.md`, `.github/instructions/`,
`.claude/rules/`, an agent's memory folder). Then run
`tools/Update-SfCopilotInstructions.ps1`: it writes
`.github/copilot-instructions.md` and `.github/skills/code-review/SKILL.md`, and
`tests/unit/CopilotInstructions.Tests.ps1` fails until they match.

---

## 1. The things that break a repository like this most often

Each of these broke an earlier project, most of them more than once.

1. **Naming a real person, tenant, subscription, GitHub handle or App id in a
   tracked file.** CLAUDE.md hard rule 11. `tests/unit/NoLiveIdentifiers.Tests.ps1`
   catches emails, ids and GitHub URLs; **nothing catches a name, so you must.**
2. **An external call outside the boundary.** CLAUDE.md hard rule 2. A `gh`
   call in a step function cannot be mocked, so its test either reaches GitHub
   or does not exist.
3. **A backslash or `\n` through Bash.** The shell turns `\v`, `\b`, `\n` into
   control characters or line breaks inside strings and regular expressions,
   silently. Use the file-edit tool, or PowerShell with a **single-quoted**
   here-string.
4. **PowerShell variable names ignore case.** `$job` IS `$Job`. Never reuse a
   parameter's name for a local, in any case.
5. **Assigning an automatic variable** (`$home`, `$host`, `$pid`, `$args`,
   `$input`), or naming a path `$p` in a script that calls `Invoke-Pester`. The
   powershell-traps skill says what each one does.
6. **A test that reads a file and matches its own comments.** Use
   `Get-SfCodeOnly` (`tests/unit/_CodeOnly.ps1`). Better: lift the function
   and RUN it (section 5).
7. **Deciding one thing in two places.** When a rule is needed in the module
   and in the app, write it once in each language and hold BOTH to one fixture
   in `tests/fixtures/`.
8. **Reporting a result that was never measured.** A check that checks
   nothing; an all-clear from no data; a timeout reported as a failure. Unknown
   is its own answer - never a pass, never a fail.
9. **Merging, force-pushing or deploying without being asked** (section 3).

---

## 2. Before you touch anything

- **Find or create the work item.** Every change belongs to one item in
  `docs/backlog/`, one file per item (`docs/backlog/README.md`).
- **See what is open:** `./tools/Update-SfBoard.ps1` prints the board. It is
  built from the items, never stored.
- **Claim it in the pull request, not in a file.** Open a draft pull request
  early whose title starts with the item ID (`ITEM-ID: what changed, in plain
  words`), so other agents can see what is being worked on.
- **Start from the latest `main`:** `git switch main; git pull --ff-only`,
  then branch.
- **Read the design section, the code you are changing, and its tests**
  before you write anything. Check the cause before you trust a write-up,
  including this repository's.

---

## 3. Branches, commits and pull requests

### Branches

`feat/<item-id>-<short-slug>`, `fix/<item-id>-<short-slug>`,
`docs/<item-id>-<short-slug>` or `chore/<short-slug>`. Lower case, dashes.

### Commits

- **Once a pull request is open, ADD commits. Never rewrite** - no amend, no
  rebase, no force push on a branch someone may have looked at.
- **Commit before you run mutation checks** (section 5), so a mutation that
  escapes is recoverable with `git checkout`.
- Subject line: `ITEM-ID: what changed, in plain words`. The body says why.
- End with your tool's attribution line (for example a `Co-Authored-By:`
  trailer). Never skip hooks or signing.

### Pull requests

- **One work item per PR** (CLAUDE.md hard rule 5).
- **No auto-merge.** Do not enable it, and do not merge your own pull request.
  **Who merges:** the owner, or the session that coordinates the work, on the
  owner's standing approval to merge a green pull request. A builder or a
  reviewer never merges. When the factory merges for itself, it merges only
  through the guard (CLAUDE.md hard rule 12).
- **Keep your branch current:** when `main` moves, merge `main` into your
  branch (do not rebase), resolve conflicts keeping BOTH sides' intent, and
  run the tests again.
- **The pull request description** has these parts, in this order:
  1. **What was wrong** - the need or the defect, and its real cause.
  2. **The fix** - what changed.
  3. **Checks** - the tests added or changed, each mutation and whether it was
     caught, the full-suite result, and the independent review's findings with
     what happened to each (section 5).
  4. **Spend** - any Azure resource, paid review or API credit the change
     uses or starts, or "none".
  5. Your tool's attribution line.
- **Close the item in the same pull request:** change its status line to
  `**DONE <date>.** PR: <branch>.`, move its board line to `Closed since this
  list was last checked`, and append a `## Done (<date>)` section: what was
  built, the tests and mutations, what was found on the way, and what was left
  out (each as a new item file).
- **File a gap the same day.** A gap you find becomes an OPEN item file in
  `docs/backlog/`, with its board line, in the current or the next pull
  request. Never hold pending work in a scratch file, a memory note or a folder
  outside the repository: no other agent can see it.

### CI

- CI (`.github/workflows/ci.yml`) runs on GitHub-hosted runners, on
  Linux and on Windows. It runs `./tools/Invoke-SfTests.ps1` and the node
  tests on both, and its last job is named
  exactly **`CI result`**: it passes only when every other job passed.
- **A pull request is green only when `CI result` passed on its head commit.**
  A wait that ends when the test jobs end, before `CI result` exists, reports a
  run as finished that is not.
- **Watch each open pull request with one wait that ends only when `CI result`
  has a conclusion on the head commit,** with a fixed time limit (section 8).
  Then read the result and act on it.
- **After each merge, watch the run on main for the merge commit** with one
  more wait of the same kind. A pull request that passed can still make main
  red (SF-CI-TEST-TIMEOUT-1: two runs on main hit the job time limit). When
  `CI result` fails on main, fix main first, before the next merge.
- Pin every action by its full commit SHA, with the version as a comment.

---

## 4. Writing: code, comments, and every word the owner reads

- **Every word the owner reads is ASD-STE100** (CLAUDE.md hard rule 9): the
  app, the status comment on a job ticket, a decider's reason, a message from
  a tool. The owner-words skill holds the rules.
- **Use the factory's own nouns and GitHub's, Azure's and Claude's own
  names.** Never invent a softer word for something that has a name.
- **Comments explain why,** often with the item ID and what went wrong
  before. Never write a comment that says a thing is done "for now" or "later"
  without an item ID.
- **A comment never names where something is deployed** (a subscription,
  tenant, resource group or App installation): it says what the code needs and
  why. Where a thing runs belongs in the work items.
- **Contract-first** (hard rule 1): every document that crosses a boundary has
  a schema in `schemas/` and a sample in `schemas/samples/`. A new or changed
  schema gets an entry in `docs/schema-changes.md` (the
  schemas-and-contracts skill).
- **Every external call lives in the boundary folder** (hard rule 2). Read
  `gh <command> --help` or `az <command> --help` before you write the call;
  the az-cli-traps skill lists the calls that have already misbehaved.

---

## 5. Tests

### Running them

```powershell
./tools/Invoke-SfTests.ps1                                          # everything CI runs
./tools/Invoke-SfTests.ps1 -TestsOnly -TestPath tests/unit/Boundary.Tests.ps1   # one file
./tools/Invoke-SfJsTests.ps1                                        # the node tests
```

- **Never run a bare `Invoke-Pester`.** The runner pins the Pester version CI
  uses and checks the install first.
- Iterate with `-TestPath`. **Run the full suite once before you push.**
- **Bring `origin/main` into the branch before every full suite and every
  push** (`git fetch origin`, then `git merge origin/main`).
- **Never use `git stash`:** the stash is shared by every worktree of the
  repository, so one agent's stash lands in another's branch.
- **Tests never call GitHub, Azure or Claude.** A test file that loads the
  module dot-sources `tests/unit/_ExternalGuard.ps1` and calls
  `Block-SfExternalCalls` in its `BeforeAll`, after every import.

### Writing them

- **Tests first** (hard rule 4).
- **Run the code, do not grep for it.** App tests lift the app's own functions
  out of the page with `tests/js/_harness.js` (`lift`, `liftAll`,
  `liftConst`) and drive them with real-shaped data. A test that checks that a
  function's NAME is in the file passes when the function is never called.
- **Test data must be able to disagree.** Two jobs with identical times cannot
  show code that mixes up times.
- When you change behaviour on purpose, rewrite the old test to the new rule,
  with a comment that says why. Never weaken it until it passes.

### Mutation checks - required for every new check

A check that still passes when the code it guards is broken is not a check.

1. Commit.
2. For each rule you added, change the code to break it (remove the line,
   invert the condition, return early).
3. Confirm the mutation **applied** (the text was found) and the test
   **failed** for the right reason (a parse error is not a catch).
4. Restore the file and confirm `git status` is clean.

Report each mutation and its result in the pull request. Every refusal of the
guard has its own mutation (hard rule 12).

### Independent review - required before every PR that changes code or a risky path

The builder reviews what it meant; somebody else reviews what it did.

1. **Before you build,** trace the code the change touches: who reads what it
   will write, and when; what runs at the same time (two events for one job,
   the hourly backstop, the merge queue); how the factory already does this.
2. **Before the pull request opens,** a SEPARATE agent (`sf-reviewer`) reviews
   the finished change. Not the builder, and not given the build's
   conversation: only the worktree, the work item, `docs/design.md`,
   CLAUDE.md, this file and the skills (review-rules, review-traps, and the
   topic skills of the area).
3. Tell it to **assume the change is wrong** and to TRACE, not skim: every
   reader of what the change writes (labels, the status comment, the item
   file); timing and concurrency (two coordinator runs at once, a worker that
   is still running, a push after the checks); and for anything that can move
   a job or merge, how it could merge an unproven commit, start a worker twice
   or leave a job stuck.
4. **The builder and the reviewer read each changed file from its start to its
   end,** and the code that uses what the change writes. They find the line of
   code that proves each new or changed sentence, label and claim. The report of
   the reviewer has the tables `files-read` and `claims` (the review-rules
   skill). The session saves the report in a file and runs
   `./tools/Test-SfReviewReport.ps1 -ReportPath <file> -Range main...HEAD`. A
   report that the tool refuses does not count: it goes back to the reviewer.
5. **Every finding is fixed with a test, or filed as its own work item** in the
   same pull request. None is dropped in silence.
6. List the findings and what happened to each in the pull request's Checks.
7. **A review covers the commit it read.** A commit added after the verdict is
   checked again by the reviewer before the pull request opens: that diff, and
   each file that it changes in full. Its table `files-read` has the files of that
   diff only (`-Recheck -Range <reviewed commit>..HEAD`). A file that a merge of
   main brought, and that the branch does not change, needs no row.

### A security pass on risky paths

When the diff touches any of these, `sf-security-reviewer` reads it after the
review and before the pull request:

- the GitHub App: its permissions, its key, and the code that gets or uses a
  token;
- the merge code and the guard (`src/SoftwareFactory/Private/guard/`, and any
  code that calls a merge);
- anything that writes to GitHub: `src/SoftwareFactory/Private/external/` and
  `src/app/external/`;
- the Azure Functions app and its infrastructure (`src/function/`, `infra/`);
- a cloud scheduled task (formerly routine) prompt or a worker start script that can act (push, label, merge,
  comment) (`src/routines/`, the start scripts of the work-type registry);
- the agent guide, `docs/agent-guide.md`: an agent on the owner's PC follows it
  with the owner's `gh` sign-in (design section 16);
- a prompt that the owner copies, in `README.md` or `docs/user-guide.md`: a
  `**Prompt: <task>**` line and the text block under it, also a new one or one
  that is removed. Other text of these two files is not a risky path;
- the rule files of this repository: `CLAUDE.md`, `AGENTS.md`, and each file in
  `.claude/` (the skills, the saved agents and the settings). They say what each
  builder and each reviewer does. No edit is too small: a branch that adds one
  entry to `.claude/skills/review-traps/SKILL.md` gets the review and the
  security pass. A work item file in `docs/backlog/` is not a rule file;
- CI: anything under `.github/`.

The pass reads each changed file in full too, tests and documents also. Check its
table `files-read` in the same way, with `-Kind securityReviewer`.

**Its brief gives the worktree and the diff range, and nothing more:** no
conclusion, no list of places to look. A brief that names what to look at
anchors it on the session's own guesses. Its MUST FIX findings are fixed like
any other.

A branch that changes the GitHub App's permissions, its key handling, a
refusal of the guard, or an identity in `infra/` also gets a Claude Security
branch scan, which the owner runs in their own Claude Code session. The session
gives the owner the line with the branch named in it:
`/claude-security scan branch <branch-name> at medium`. A line that does not
name the branch is wrong.

**The saved agents** (`.claude/agents/`): `sf-builder` builds one item to a
pushed branch; `sf-reviewer` is the independent reviewer, read-only;
`sf-security-reviewer` is the security pass. Give the builder and the reviewer
only what is special about the item: the item ID, the worktree, the files
other open branches own, and where to look hardest. A change to documents only
is exempt from the review, but not when it touches a path of the list above.

---

## 6. The gates CI runs

All are run by `./tools/Invoke-SfTests.ps1`:

| Gate | What trips it |
|---|---|
| PSScriptAnalyzer | an analyzer error or a syntax error in `src/` or `tools/`, a file that the analyzer did not read, or an analyzer that did not finish |
| Source hygiene | a control character (usually from a shell escape) |
| No live identifiers | an email outside documentation domains, a real-looking id, a GitHub URL that names a real account |
| Boundary | an external call outside the boundary folders |
| Ledger | a malformed item file or Open board line, or an open item off the board |
| Copilot instructions | a generated file that does not match its sources |
| CI result | a `CI result` job that passes on any result but success, does not need every job, or passes on shares of the test files that do not agree |

---

## 7. Working with the owner

- **The owner is not a programmer.** In conversation, lead with what a change
  means for the factory and the target, then stop. Keep function names and
  file paths in the pull request, not in the chat.
- **Keep answers short.** The finding in one sentence; say what a thing IS.
- **Decisions that are the owner's** (design section 12): scope, spend, who
  presses merge, the Azure Functions coordinator, cut-over to a real target,
  and anything that reverses an earlier decision. Ask with clear options and
  a recommendation. Do not ask about things the code can answer.

---

## 8. Things you must never do

- **Put a secret anywhere** in the repository, a log, an issue, a comment or
  a test: a private key, a token, a password, a connection string. Keys live
  only in Key Vault, or in the GitHub or Claude secret stores.
- **Handle the GitHub App's private key.** Never read it, print it, copy it or
  pass it on. If the factory holds the key, it stays in Key Vault and code
  asks Key Vault to sign; nothing takes the key out.
- **Start, change or delete anything in Azure** without the owner's explicit
  go-ahead in the conversation.
- **Point the factory at a real target repository** before cut-over. Probes
  and flows run against the sandbox repositories.
- **Start, re-run or cancel a GitHub Actions run by hand** (`gh workflow run`,
  `gh run rerun`, `gh run cancel`). CI starts by itself on a push.
- **Use `git stash`.**
- **Run `git <command> --help` or `git help <command>`.** On Windows, Git
  opens that help page in the owner's browser. Use `git <command> -h`, which
  prints short help in the terminal.
- **Run a git command that asks for a message in an editor.** On the
  owner's PC, Git opens a code editor window on the owner's screen and
  waits. Give every `git commit` a message with `-m` or `-F`, and every
  `git merge` the option `--no-edit`. Set the environment variable
  `GIT_EDITOR` to `true` in each shell that runs git. Never rebase.
- **Open a window on the owner's screen** from a test or a tool. A test
  that starts a process starts it with no window (`-NoNewWindow`, or
  `CreateNoWindow`).
- **Leave a background process running** (a watch loop, a dev server, a
  `tail -f`) after its task ends. Every wait loop has a fixed limit, and it
  ends before you report.
- **Merge, force-push or rewrite `main`.** A bad change is undone by a revert
  pull request.
- **Commit generated or local files**: build output, screenshots you made for
  yourself, anything under a temp folder.

---

## 9. When you are unsure

Stop and ask. The cost of a question is a minute; the cost of a guess is a
lost afternoon, or a merge that nothing proved.
