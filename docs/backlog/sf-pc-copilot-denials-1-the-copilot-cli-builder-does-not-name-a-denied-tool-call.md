# SF-PC-COPILOT-DENIALS-1: the Copilot CLI builder on the PC does not name a tool call that Copilot CLI denied

**OPEN.** Filed 2026-12-08 by SF-PC-BUILDER-GH-DENIED-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 114 | **SF-PC-COPILOT-DENIALS-1** | **When Copilot CLI denies a tool call of the PC builder, the report of the PC run does not name the call** |

## What is wrong

SF-PC-BUILDER-GH-DENIED-1 made the status script of the Claude Code builder
on the PC name each tool call that Claude Code denied. It reads
`permission_denials` from the JSON result in `worker.log`.

The Copilot CLI builder has no such report. Since 2026-12-24, the reason of
its status script says that the denials are Not known (see Built below). It
still names no call. Copilot CLI 1.0.117 has
`--output-format json` ("JSONL, one JSON object per line"), and in a `-p`
run "a tool permission request that would prompt is denied" (`copilot
--help` and `copilot help permissions`, read 2026-12-08). The help names no
field or event of the JSON output for a denied call. So the factory cannot
read a denial from that output without a measurement, and the call of the
Copilot CLI builder did not change.

SF-COPILOT-CLI-1 measured a Copilot CLI call that denied `git push` and
`gh`. If the PC builder call is denied the same way, the report says that the
denials are Not known. It does not name the call.

A second gap came from the release notes check (SF-CHANGELOG-WATCH-SHELL-1,
closed with that check). In a gh aw run (run 50192015669, 2026-12-18),
Copilot CLI ran `cd <dir> && sed -n ... | cut ...`, and `sed`, `cut` and
`cd` were not on its allow list. The same run refused `python3` and `awk`.
So Copilot CLI checks some commands of a shell line, and not others. The PC
builder runs with `--allow-all-tools` and `--deny-tool shell(curl)`
(`Get-SfPcWorkerCommand`). Whether a line such as `cd x && curl ...` gets
past that deny rule is not known.

## What to build

1. Probe: one `copilot -p` run with `--output-format json` and a
   `--deny-tool` rule for one harmless command, in an empty folder, with
   the owner's go-ahead. Record each JSON line that names the denied call.
2. If a line names it: add `--output-format json` to the Copilot CLI call
   (`Get-SfPcWorkerCommand`), and read the denials in the status script, as
   for Claude Code. Cite the probe and its date.
3. If no line names it: record that in this item as measured. The item
   closes when parts 4 and 5 are done too.
4. In the same probe, run `curl`, `cd x && curl` and `echo x | curl` with
   the builder's deny rule, and record which ran. If one ran, tighten the
   call (a test and a mutation check) or ask the owner.
5. When this item and SF-PC-OWN-END-DENIALS-1 are both on main: name a
   Copilot CLI builder that posted its own end record too. That item adds a
   walk over the worker folders on the PC (`PcWorkerDenialReport.ps1`). The
   walk leaves out a Copilot CLI worker (`Get-SfPcDenialTool` gives `other`),
   so the report says nothing about its denials. The line for such a worker
   must hold the words of the status script: "Permission denials of Copilot
   CLI: Not known. The factory cannot read denied tool calls from the output
   of Copilot CLI."
   - Write these words in one place, and use them for both.
   - Show the line one time for each ended worker, with the mark for Not
     known, not the mark for shown. If the probe finds a way to read the
     denials, a later run can then still name them.
   - Read no `worker.log` for the line.
   - The words in a line of a status script count as that one time. The
     check for them looks for "Claude Code" now (`Get-SfPcStatusDenials`).
   - Correct the comment that says the log "names none": no probe measured
     that.

## What it must prove

- The probe output, recorded in this item with the Copilot CLI version.
- A table of the chained `curl` commands and whether each ran. A command
  that ran gets a fix with a test, or an owner decision.
- If the call changes: a test with a planted `worker.log` that names the
  denied command in the reason of the status script, a test that a log it
  cannot read is Not known, and a mutation check for each rule.
- For part 5: a test with a Copilot CLI builder that posted its own end
  record. The next PC run gives the Not known line, and the run after it
  gives no line. A mutation check for each rule.

## Built (2026-12-24): the status says Not known

Branch: fix/sf-pc-copilot-denials-1-the-report-names-the-call. This part
needed no probe. The item stays open.

**What was wrong.** The status script of an ended Copilot CLI builder said
nothing about denied tool calls. A reader can take silence for "none denied"
(CLAUDE.md hard rule 13).

**What changed.** When a Copilot CLI builder ended, the reason of its status
script now ends with: "Permission denials of Copilot CLI: Not known. The
factory cannot read denied tool calls from the output of Copilot CLI." The
words come after each end: exit code 0, another exit code, no exit code, and
an `exit.json` that the script cannot read. The script does not read
`worker.log` for them. The call of Copilot CLI did not change. Design section
7 (A denied tool call names itself) says the same.

**Who reads the reason.** `Invoke-SfPcWorkerRun` puts it into the report line
of the worker. It never goes into the end record on GitHub: the present tests
of `PcWorkerStart.Tests.ps1` prove that for each status answer that ends a
worker. The longest new reason is far below the 1000 characters of the schema.
The tool comes from the status script of the work type, so a `worker.json`
with no tool gives the same words.

**Tests.** `PcWorkerScript.Tests.ps1`: one test for each of the four ends,
with a `worker.log` that the script must not read, and a `worker.json` with no
tool. They failed first on the missing words. Two more tests: a worker that
runs, and a worker that never started, get no words about denials. The old
test that asked for no reason is replaced, because the rule changed.

**Mutation checks.** 6 applied, 6 caught: no words at all, the log read as
output of Claude Code, and the words dropped at each of the four ends.

**The full suite.** `./tools/Invoke-SfTests.ps1` on Linux, with main merged
in, passed. Commit 6353cf1f records it. `main` was merged into the branch again
after that commit, and the full suite did not run here on that result. `CI
result` on the pull request runs it on the last commit.

**Not measured on Windows.** The builder ran the tests on Linux only. No
Copilot CLI builder ran on the PC with this code. SF-PC-WORKER-SANDBOX-1 holds
the live run of that call.

**What stays open.** The probe, the question of the chained `curl` commands,
part 5, and every proof in What it must prove.
