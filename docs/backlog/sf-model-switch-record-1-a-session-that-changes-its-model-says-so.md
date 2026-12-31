# SF-MODEL-SWITCH-RECORD-1: no record says that a Claude session changed its model after its start

**OPEN.** Filed 2026-12-31 by SF-MODEL-NEWEST-1. Kind: design and code.

> **Open board** | Open work | 151 | **SF-MODEL-SWITCH-RECORD-1** | **Claude Code can move a session to an older model while it works, and no record of the job says so** |

## What is wrong

The claim comment names the model at the start of a cloud session
(SF-MODEL-NEWEST-1). Claude Code can change the model later. When a safety
classifier flags a request of Opus 5.6, "most often for cybersecurity or biology
content", Claude Code can run it again on another model: Opus 4.8 for
cybersecurity. "After a fallback, the session continues on the fallback model"
(https://code.claude.com/docs/en/model-config.md, Automatic model fallback,
read 2026-12-31).

A security reviewer reads such content. So its verdict can come from an older
model than the claim names. How often this happens is not measured.

## What to do

- Read the models of the session one more time when the worker writes its end
  record or its review record. Use the reader of SF-MODEL-NEWEST-1.
- If the session used more than one model, the record names each one.

## What it must prove

- A log with two models gives both, in the order of their first use.
- A log with one model gives no extra line.
- A log that cannot be read gives Not known, and the end record is still
  written.
- The control panel shows the change beside the model used.
