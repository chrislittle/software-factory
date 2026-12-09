# SF-PC-COPILOT-DENIALS-1: the Copilot CLI builder on the PC does not name a tool call that Copilot CLI denied

**OPEN.** Filed 2026-12-08 by SF-PC-BUILDER-GH-DENIED-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 109 | **SF-PC-COPILOT-DENIALS-1** | **When Copilot CLI denies a tool call of the PC builder, the report of the PC run does not name the call** |

## What is wrong

SF-PC-BUILDER-GH-DENIED-1 made the status script of the Claude Code builder
on the PC name each tool call that Claude Code denied. It reads
`permission_denials` from the JSON result in `worker.log`.

The Copilot CLI builder has no such report. Copilot CLI 1.0.117 has
`--output-format json` ("JSONL, one JSON object per line"), and in a `-p`
run "a tool permission request that would prompt is denied" (`copilot
--help` and `copilot help permissions`, read 2026-12-08). The help names no
field or event of the JSON output for a denied call. So the factory cannot
read a denial from that output without a measurement, and the call of the
Copilot CLI builder did not change.

SF-COPILOT-CLI-1 measured a Copilot CLI call that denied `git push` and
`gh`. If the PC builder call is denied the same way, the report says only
that the worker ended with no end record.

## What to build

1. Probe: one `copilot -p` run with `--output-format json` and a
   `--deny-tool` rule for one harmless command, in an empty folder, with
   the owner's go-ahead. Record each JSON line that names the denied call.
2. If a line names it: add `--output-format json` to the Copilot CLI call
   (`Get-SfPcWorkerCommand`), and read the denials in the status script, as
   for Claude Code. Cite the probe and its date.
3. If no line names it: record that in this item, and close it as measured.

## What it must prove

- The probe output, recorded in this item with the Copilot CLI version.
- If the call changes: a test with a planted `worker.log` that names the
  denied command in the reason of the status script, a test that a log it
  cannot read is Not known, and a mutation check for each rule.
