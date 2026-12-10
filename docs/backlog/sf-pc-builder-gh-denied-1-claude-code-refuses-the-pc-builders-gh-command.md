# SF-PC-BUILDER-GH-DENIED-1: Claude Code refuses the PC builder's gh command, so the builder cannot read its start record

**DONE 2026-12-10.** PR: docs/sf-pc-worker-sandbox-1-fifth-run. Filed 2026-12-08 by SF-PC-WORKER-SANDBOX-1. Kind: probe and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-PC-BUILDER-GH-DENIED-1** | 2026-12-10. **The PC builder's call allows the PowerShell tool, and the fifth sandbox run pushed a branch with no denial.** |

## The fourth sandbox run (2026-12-10)

SF-PC-WORKER-SANDBOX-1 has the run. What it measured for this item:

- The builder's `gh api` read of its start record ran with no denial. Its
  `gh` post of the end record ran too.
- Claude Code denied two calls of the `PowerShell` tool, both runs of
  `./tools/Invoke-SbTests.ps1`. The call allows `Bash` only.
- `worker.log` held one JSON result. Each entry of `permission_denials` had
  `tool_name`, `tool_use_id` and `tool_input`, and `tool_input` had the
  keys `command` and `description`. So the key `command` is measured, for
  the `PowerShell` tool.
- The permissions page (https://code.claude.com/docs/en/permissions.md,
  read 2026-12-10) says: "PowerShell permission rules use the same shape
  as Bash rules, and a bare `PowerShell` or `PowerShell(*)` matches every
  command." The setup page (https://code.claude.com/docs/en/setup.md, read
  2026-12-10) says that Claude Code uses Git Bash for the Bash tool when Git
  for Windows is installed. Neither page says when a session picks the
  PowerShell tool over Bash.
- The third run's denied `gh api` command may also have gone through the
  `PowerShell` tool. The builder's words were the only record, so this is
  not verified. The six probes asked for one `gh api` read, and each ran it.

**The fix (point 2 of What to build)** is built: the section "Built on
branch fix/sf-pc-builder-gh-denied-1-powershell-tool" below. A fifth
sandbox run is still to show a pushed branch.

## What is wrong

Measured in `factory-sandbox` on 2026-12-08 (SF-PC-WORKER-SANDBOX-1, the
third run, job ticket 11). The PC command started the Claude Code builder
with these words of the factory's call:

```
claude -p <brief> --permission-mode acceptEdits --allowedTools Bash --permission-prompts none
```

The builder's first command was `gh api repos/<owner>/factory-sandbox/issues/comments/<id>`,
the read of its start record that the brief names. Claude Code asked for
approval, and with `--permission-prompts none` it denied the call. The
builder said so in `worker.log`, built nothing, pushed nothing and wrote no
end record. It did not guess its task from another comment, which is right.

The documentation says this call should have run:

- https://code.claude.com/docs/en/headless.md (read 2026-12-08), Auto-approve
  tools: listing `Bash` allows shell commands, except in a run that starts in
  auto mode.
- The same page: with `acceptEdits`, shell commands outside the read-only set
  need an `--allowedTools` entry or a `permissions.allow` rule.
- https://code.claude.com/docs/en/permissions.md (read 2026-12-08): a
  compound command runs with no prompt only when every subcommand is allowed.

So the cause is not verified. Possible causes, none measured: the worker
session started in another permission mode (from the owner's settings), the
bare `Bash` entry was dropped, or the command the builder ran was compound.

Until this is fixed, no Claude Code builder on the PC can finish a job. Each
start costs the job a round: the next PC run writes the end record `failed`.

## The probes (2026-12-08)

The maintainer ran six probes on the owner's PC (Claude Code 2.1.319, no
`defaultMode` in the owner's user settings), with the owner's go-ahead. Each
used the factory's call words (`-p`, `--permission-mode acceptEdits`,
`--allowedTools Bash`, `--permission-prompts none`), a brief that ran one
`gh api` read, and no window. None built, pushed or posted anything.

| Probe | Where it started | Folder | Result |
|---|---|---|---|
| A | the maintainer's session | an empty folder | the read ran, 0 permission denials |
| B | the maintainer's session | a clone of `factory-sandbox`, after reading `.claude/agents/factory-builder.md` | the read of the start record ran, 0 denials |
| C | the maintainer's session, through `Start-SfPcWorkerProcess` and `run-worker.ps1` | a clone | the read ran |
| D | as C, with every `CLAUDECODE`, `CLAUDE_CODE_*` and `CLAUDE_AGENT_SDK_*` variable removed | a clone | the read ran |
| E | a Claude Code Desktop scheduled task in the mode "Settings default", as C | a clone | the read ran |
| F | the same task, as D | a clone | the read ran |

`factory-sandbox` has no `.claude/settings.json`. So the denial of the third
run did not come back, and its cause is not known. What the probes did not
copy: the builder's full brief (they used a short one), and the exact
command that the builder ran. The builder's own words in `worker.log` are
the only record of that command.

## What to build

1. Make the next denial explain itself. The builder's call writes its
   result as JSON (`--output-format json`, which has the field
   `permission_denials`, seen in probe A), and the status script reads the
   denied tool and command into the report line. A denial is shown as data,
   never obeyed.
2. Run the fourth sandbox run (SF-PC-WORKER-SANDBOX-1). If it is denied
   again, the report names the command, and this item changes the call to
   the form a probe then proves. Allow only what the builder needs, and cite
   the page and the date.
3. Check the Copilot CLI call the same way (SF-COPILOT-CLI-1 measured a call
   that denied `git push` and `gh`).

## Built on branch fix/sf-pc-builder-gh-denied-1-denial-report (2026-12-08)

Points 1 and 3 of "What to build". Point 2, the fourth sandbox run, is
still to do, so this item stays OPEN.

**Point 1: a denial names itself.**

- The Claude Code builder's call (`Get-SfPcWorkerCommand`) adds
  `--output-format json`. The headless page
  (https://code.claude.com/docs/en/headless.md, read 2026-12-08) says that
  `json` gives the result with the session id and metadata, and that the
  result message lists the denials in `permission_denials`. The Agent SDK
  TypeScript page (https://code.claude.com/docs/en/agent-sdk/typescript.md,
  read 2026-12-08) gives each denial `tool_name`, `tool_use_id` and
  `tool_input`, with no fields for `tool_input`. Probe A measured only
  that the `json` output has the field: its list was empty. So the key
  `command` of a Bash denial is not verified. A denial with no `command`
  shows its tool only. The fourth sandbox run is to measure it.
- When a Claude Code builder ended (finished, failed, or gone with no exit
  code), the status script reads `worker.log`
  (`Read-SfPcWorkerDenials`, `ConvertFrom-SfPcWorkerDenials`). Its reason
  names the count, then at most 3 denials with the tool and the command
  (`Get-SfPcWorkerDenialWords`).
- A denied command is text from a tool (`ConvertTo-SfPcToolText`, the rule
  that the git error of a clone already used): line breaks become spaces,
  control and format characters go, double quotes become single quotes. A
  tool name is cut at 60 characters, a command at 200. The clone error text
  now uses the same function, with one change: a tab or a lone carriage
  return becomes a space, where before it was removed (`fatal:<tab>bad` gave
  `fatal:bad`, and now gives `fatal: bad`). The longest reason
  fits the 1000 characters of the worker-script-result schema (a test).
- `Invoke-SfPcWorkerRun` puts the status reason into the report line of the
  worker, cleaned, and never into the end record. So a denied command never
  goes to GitHub (a test reads the end record).
- A `worker.log` that is missing, larger than 8 MB, not the JSON result, or
  not in the documented shape is Not known for the denials, never "no
  denials".
- The readers of `worker.log` and of the builder's output: before this
  branch, no code read `worker.log` (only a test, which still passes). The
  wrapper (`run-worker.ps1`) sends stdout and stderr to the file, so the
  reader finds a one-line result with a line from stderr before or after
  it (a test with the real wrapper). The JSON output changes only what
  Claude Code prints: the builder still posts its own end record with `gh`,
  as its brief says. The sign-in read (`claude auth status`) is a separate
  call and did not change. `PcWorkerProcess.ps1` did not change.

**Point 3: Copilot CLI.** Copilot CLI 1.0.117 has `--output-format json`,
but its help names no field or event for a denied tool call (`copilot
--help` and `copilot help permissions`, read 2026-12-08). So the Copilot
CLI call did not change, and its status script says nothing about denials.
SF-PC-COPILOT-DENIALS-1 holds the probe that decides it.

**Tests.** `tests/unit/PcWorkerScript.Tests.ps1`: the read of `worker.log`
(the documented shape, an empty list, a file tool, lines from stderr before
and after the result, a result on many lines, and 17 shapes that are Not
known), the words (count, at most 3, cleaning, the cuts), the status answers
(finished, failed, gone, missing or plain-text log, a log over 8 MB, a
worker that runs, the Copilot CLI builder, the longest reason against the
schema), one run of the real wrapper, and the new call words.
`tests/unit/PcWorkerStart.Tests.ps1`: the reason in the report line for
finished, failed and not-running, and never in the end record; the reason
when the worker wrote its own end record; the cleaning of a reason in the
line.

**Mutation checks: 31 applied, 30 caught.** Each rule was broken once:
the call words, each cleaning step and cut, each check of the JSON shape,
the size limit, the Not known words, the 3-denial limit and the count of the
rest, the tool check for Copilot CLI, the reason of each status answer, the
report line in both paths, the end record body, and the cleaning in the run.
The survivor: removing the check that a denial is an object. It is
equivalent: PowerShell gives no value for a text key on a text, a number or
a list, so the tool_name check then says Not known.

**Notes, no change.**

- A cut at 60 or 200 characters can split a character that is two UTF-16
  units in two. The clone error text had the same cut before this branch.
- A forged `worker.log` on the PC can change only the report line of the
  Desktop task. The reason never goes to GitHub, and nothing acts on it.

**Review of 2026-12-08 (FIX FIRST, 1 must-fix), and what was done.**

1. Must fix: three places said that probe A measured the shape of a Bash
   denial. Probe A had 0 denials. Fixed in docs/design.md, the help of
   `ConvertFrom-SfPcWorkerDenials` and the test comment: the shape comes from
   the Agent SDK page only, and the fourth sandbox run is to measure it
   (What it must prove). "Measured shape" became "documented shape".
2. The clone error text: a tab or a lone carriage return is now a space.
   Recorded above.
3. a. A reason of a status answer that is Not known, and of a stop answer
   that failed, went into the report line as the script wrote it. That was
   there before this branch. Fixed here: `Invoke-SfPcWorkerRun` cleans both
   with `ConvertTo-SfPcToolText`. Two new tests in
   `tests/unit/PcWorkerStart.Tests.ps1`; mutation checks 2 applied, 2
   caught.
   b. The analyzer stop of the full suite ("A parameter cannot be found that
   matches parameter name 'Function'"): SF-RUNNER-STOP-1 already tracks
   this defect. This branch adds a section "Found again 2026-12-08" to it,
   not a second item.
4. Two notes, recorded above.

**Still to do: point 2.** The fourth sandbox run (SF-PC-WORKER-SANDBOX-1).
If Claude Code denies the call again, the report line names the command.
Then this item changes the call to the form that a probe proves.

## What it must prove

- A test with the boundary mocked: a builder result with a permission denial
  gives a report line that names the denied command.
- A mutation check for each rule.
- The key `command` in `tool_input`: the fourth sandbox run (2026-12-10)
  measured it for a `PowerShell` denial. For a `Bash` denial it is still
  not measured. A report line that names a denied command is not yet seen
  in a run: the builder posted its own end record, and the next report did
  not read it (SF-PC-OWN-END-DENIALS-1).
- In `factory-sandbox`: a Claude Code builder on the PC reads its start
  record, pushes its branch and posts its end record
  (SF-PC-WORKER-SANDBOX-1).

## Built on branch fix/sf-pc-builder-gh-denied-1-powershell-tool (2026-12-10)

Point 2 of What to build: the call changes to the form that a probe proved.
The owner said: "lets fix as you stated to support bash & powershell".

**The probe (2026-12-10, on the owner's PC, Claude Code 2.1.319).** An
empty temporary folder held one script, `run.ps1`, that prints one line.
The brief asked Claude Code to run `./run.ps1` with the PowerShell tool.
The call words were the factory's, with `--output-format stream-json
--verbose` so that the tool name of each call shows. Nothing reached
GitHub, and the folder was deleted after.

| `--allowedTools` | Tool used | Denials | Result |
|---|---|---|---|
| `Bash` | PowerShell | 1: `PowerShell` `./run.ps1` | the script did not run |
| `Bash,PowerShell` | PowerShell | 0 | the script ran and printed its line |

A first probe with `Get-Date` had no denial with either list. Claude Code
allows a read-only command with no rule, so that probe proved nothing and
is not counted.

**The change.** `Get-SfPcWorkerCommand` gives `--allowedTools
Bash,PowerShell`. `claude --help` (2.1.319) says the flag takes a "Comma or
space-separated list of tool names". The permissions page
(https://code.claude.com/docs/en/permissions.md, read 2026-12-10) says a
bare `PowerShell` rule matches every command. So the builder can run every
shell command through either tool, as the bare `Bash` rule allowed before.
This is reasoning, not a measurement: Bash on the PC can start `pwsh`, so
the PowerShell rule adds a second way to the same commands. That both
tools have the same checks is not verified. On macOS, how Claude Code
treats a tool name that it does not have is not verified
(SF-WORKER-START-PC-MAC-1).

**Tests.** `tests/unit/PcWorkerScript.Tests.ps1`: the call words; a test
that the one `--allowedTools` value holds exactly `Bash` and `PowerShell`;
the read of a PowerShell denial in the shape that the fourth sandbox run
measured (`tool_input` with `command` and `description`).

**Mutation checks: 4 applied, 4 caught.** Each changed the one value in
`Get-SfPcWorkerCommand`, and each made both call tests fail: `Bash` only,
`PowerShell` only, `Bash PowerShell` with a space, and `Bash,PowerShell,Edit`.
The file was restored after each, and `git status` was clean.

This item stays OPEN until a sandbox run shows a pushed branch.

## Done (2026-12-10)

- Built: the denial report (PR 101) and the builder call
  `--allowedTools Bash,PowerShell` (PR 105). The sections above have the
  code, the tests and the mutation checks of each branch.
- Measured: the fifth sandbox run (SF-PC-WORKER-SANDBOX-1, job ticket 49)
  ran the builder with that call. It read its start record, ran the sandbox
  tests, pushed its branch and posted its end record. Claude Code denied
  none of its calls.
- Left out, each as its own item:
  - A report line that names a denied command is not yet seen in a run
    (SF-PC-OWN-END-DENIALS-1).
  - The key `command` of a `Bash` denial is not measured
    (SF-PC-BASH-DENIAL-KEY-1).
