# SF-WORKER-START-PC-1: a command on the PC reads the start records and runs the scripts of the PC work types

**DONE 2026-12-05.** PR: feat/sf-worker-start-pc-1. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code and sandbox run. SF-FLOWS-1 needs it.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORKER-START-PC-1** | 2026-12-05. **A command of the module now reads the start records of the PC work types and runs their start, status and stop scripts on the PC** |

## What it is

Design section 7 (How a worker starts), the place `pc`. The PC is the
owner's computer, with Windows or macOS. The contract is built
(`New-SfWorkerScriptInput`, `ConvertFrom-SfWorkerScriptResult`, schemas
`worker-script-input` and `worker-script-result`).

The part to build is decided (SF-PC-WORKERS-DECISION-1, by the maintainer,
inside the owner's limits of 2026-11-30): one local scheduled task of
Claude Code Desktop, whose fixed prompt runs one command of the factory
module. The owner makes the task once, and presses nothing after that.
Nothing uses Windows Task Scheduler. The command is tested code, and the
model decides nothing about a job.

This item builds:

- the command of the module that reads the start records of the PC work
  types from GitHub, through the boundary folder, and runs the scripts. It
  makes one pass and ends, with a time limit;
- the fixed prompt of the Desktop task, and the line of the bootstrap's
  Your actions that gives it (design section 13);
- the start, status and stop scripts of the Claude Code builder on the PC,
  as templates that SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1 writes into a target;
- the same for the GitHub Copilot CLI builder on the PC (SF-COPILOT-CLI-1
  measured the call);
- the call that starts the Copilot cloud agent, with `gh` as the owner
  (SF-COPILOT-AGENT-START-DECISION-1, choice A), with
  SF-WORKER-START-GITHUB-1.

SF-REVIEWER-RULES-CHECKOUT-1 builds the scripts of the Claude reviewer and
the Claude security reviewer on this command. SF-MODEL-CHOICE-1 makes the
start scripts hand the model and the effort to the tool.

The command and the scripts use nothing that only Windows or only macOS
has: no Windows Task Scheduler, no launchd, no registry key and no path of
one system. SF-WORKER-START-PC-MAC-1 runs the part once on macOS.

## What it must prove

- The command chooses a start record by its author
  (`Test-SfTrustedCommentAuthor`): a test with a fake start record from
  another account starts nothing.
- A kill-resume test: stop the command after the start, run it again, and
  one worker runs for the start record. A start record with its end record
  starts nothing.
- The start script runs from a clone of the default branch. A test: a job
  branch that changes the script does not change what runs.
- A start script answer of `refused` or `failed` gives the end record
  `failed`. A Not known answer writes nothing.
- A worker that ended with no end record gets the end record `failed`.
- The stop script runs for a job ticket with `factory:stopped`, and ends
  the worker's process.
- Whose account writes a PC reviewer's verdict and end record, so that they
  count from a trusted source of its kind (design section 5).
- The shared PC limit holds: with 4 PC builders running, no fifth starts.
- What a job does after a day with the PC off (design section 14.3).
- A mutation check for each rule, and no wait with no limit.
- One sandbox run: a job from Ready to a pushed branch on the PC.
- The Desktop task runs the command: a local scheduled task of Claude Code
  Desktop with the fixed prompt runs the command, and the run's session
  shows what the command printed. The prompt holds no job details.
- A sandbox run where nothing is pressed after the task is made: a job goes
  from Ready to a pushed branch on the PC, and the owner presses nothing
  from the start record to the end record. Record each permission prompt
  of the first run, and that a later run shows none.
- The interval that the Your actions line names, with its source: the form
  takes one hour at the shortest, and a task that Claude sets can run more
  often (https://code.claude.com/docs/en/desktop-scheduled-tasks.md, read
  2026-11-30). Measure the wait of one start record, and what one run uses
  of the owner's plan, against the spend limit (SF-SPEND-LIMIT-1).
- Whether a worker that the command started still runs after the session
  of that run ends (not verified).
- What a run does while the run before it still works: the page lists "the
  previous run was still in progress" as a reason for a skipped run.
- Whether the Claude Desktop app opens by itself when the owner signs in to
  the computer (not verified: the page does not say). If it does not, say
  what the owner sets once, with a source, and use nothing that only one
  operating system has.
- A test that the command and the script templates hold no Windows-only
  path and no call that only one operating system has.
- The Your actions line of the bootstrap, with the exact prompt, in plain
  words, and its test.

## Done (2026-12-05)

What was built (design section 7, How the PC command works; section 13):

- `Invoke-SfPcWorkerRun`: one pass with a time limit. It reads the start
  records of the PC work types, chooses them by their author, claims each
  start, waits 10 seconds and reads again, and only the lowest claim
  starts. It makes a new clone of the default branch for each worker, and
  runs the start script from the default branch. A `refused` or `failed`
  answer writes the end record `failed`. A Not known answer writes
  nothing. A worker that ended with no end record gets the end record
  `failed`, after a fresh read. `factory:stopped` runs the stop script.
  The shared PC limit of 4 holds, the pause stops new starts, and a run
  posts at most 8 claims.
- `Invoke-SfPcWorkerScript` and the boundary files `PcWorkerProcess.ps1`
  (start, read and stop a worker process by its id and start time, with a
  hidden window) and `PcWorkerGitHub.ps1` (the login of `gh`, and a clone
  with a time limit). `Invoke-SfWorkerScript` lost its second wait with no
  limit (measured hang, 2026-12-05).
- The claim reader `Get-SfWorkerClaims`, shared with the cloud part.
- The fixed prompt `src/SoftwareFactory/Templates/pc-worker-task.prompt.md`,
  and the Your actions line of the bootstrap with the steps of the Desktop
  scheduled tasks page (read 2026-12-05) and the exact prompt.
- The start, status and stop templates of `claude-code-pc-builder` and
  `copilot-cli-pc-builder`.

Tests: `tests/unit/PcWorkerStart.Tests.ps1` (58, with kill-resume at each
of 6 steps), `tests/unit/PcWorkerScript.Tests.ps1` (34, with real local
processes and a scan for calls that only one operating system has), and 2
new tests in `tests/unit/Bootstrap.Tests.ps1`. One Bootstrap test was
narrowed on purpose: its `import` matched `Import-Module` in the prompt.

Mutation checks: 38 applied, 38 caught. The first run had 5 survivors (the
role of the entry, the stop after the claim, the claim cap, the time before
a script, the wait with no limit). Each got a test, and the five reruns
were caught. The removal of `-NoNewWindow` in the process test was not run
as a mutation: it opens a window on the owner's screen.

Found on the way:

- The process test opened a console window on the owner's screen: its fake
  tool started a child with no `-NoNewWindow`. Fixed. Measured on Windows
  11 on 2026-12-05: a worker from `Start-SfPcWorkerProcess` (the wrapper,
  a pwsh tool, its child and their console host) has no visible window.
  The test now checks that on Windows. The processes that Claude Code or
  Copilot CLI start are not measured (SF-PC-WORKER-SANDBOX-1).
- The claim cap said "time limit" in the report. It has its own sentence.

Not done here, each its own item:

- The Desktop task with nothing pressed, its permission prompts, the run
  length, worker survival after the session, the app at sign-in, and a day
  with the PC off: SF-PC-DESKTOP-TASK-RUN-1. No Desktop task was made.
- A live run by hand in `factory-sandbox`: SF-PC-WORKER-SANDBOX-1. The
  scripts must be on the sandbox's default branch first.
- Two PCs for one target: SF-PC-WORKER-TWO-PCS-1.
- The worker folders stay on the PC: SF-PC-WORKER-FOLDERS-1.
- Whose account writes a PC reviewer's record: the command starts no PC
  reviewer that would not count (note in SF-REVIEWER-SOURCE-MATCH-1). The
  reviewer scripts are SF-REVIEWER-RULES-CHECKOUT-1.
- The stop at a time limit: note in SF-WORKER-TIME-LIMIT-1.
- The Copilot cloud agent start call: left to SF-WORKER-START-GITHUB-1
  (note there).
- macOS: SF-WORKER-START-PC-MAC-1.

Full suite: 3988 passed and 1 failed. The failure was the word gate on one
word in SF-PC-WORKER-FOLDERS-1. After the fix, that gate, the ledger, the
identifier and hygiene gates, and the node tests passed.

**Review round 1 (2026-12-05), FIX FIRST.** Each finding, and what was done:

- MUST FIX (High): the brief told the worker to read the newest comment
  with the start record's first line. Any account that can comment could
  post a newer one and give the worker its task. Fixed: the command writes
  the id of the start record it checked by its author into
  `start-record.json` in the worker folder. The start script refuses a
  start without a valid id for its job, and the brief names only
  `gh api repos/<owner>/<repo>/issues/comments/<id>`, as the cloud worker
  does. A file, not a schema field: only the module on the PC writes and
  reads it, and a version 2 of worker-script-input would stop the cloud
  scripts, which refuse every version but 1. Tests: a forged newer comment
  from a stranger with the same first line, the brief, and four bad files.
  No other place in the branch tells a model or a script which comment to
  read. The agent templates on main say "the start record" and name no
  comment; the brief gives the id.
- NOTE: the Your actions line now names `gh auth setup-git` for the https
  clone (gh help, gh 2.98.0, read 2026-12-05), and the `claude` and
  `copilot` commands on PATH and signed in, for the work types that are on.
- NOTE: the command now reads the labels again after the clone, just
  before the start script. A test stops the job during the clone.
- NOTE: the job-branch test could not fail. The fake clone now holds the
  job branch's start script when it clones that branch, and the test checks
  that the clone is of `main` and holds main's script.
- NOTE: main merged (SF-RECORD-WRITE-1), with no conflict. A PC reviewer's
  brief now asks for its own record comment: the verdict first, the text
  after `Record line:` of its start record last, and no end record after
  it. It posts the end record `failed` only when it cannot finish. The
  command's own end bodies stay end records with `failed`: design section
  5 says a reviewer that cannot finish posts the end record with `failed`,
  and the command never writes a record for a reviewer.

Mutation checks of this round: 13 applied, 13 caught (the brief by id,
the claim id in place of the record id, a start with no id, a file of
another job, an id of 0, the label read before the start, the word of the
security reviewer, the end record after the record, the claude, copilot
and git lines, the needs from the plan, and the clone of the job branch).

Full suite after review round 1: 4043 passed, 0 failed.
