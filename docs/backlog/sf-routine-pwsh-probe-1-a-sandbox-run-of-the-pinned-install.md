# SF-ROUTINE-PWSH-PROBE-1: a factory-sandbox run proves the pinned PowerShell install and the push rule of the coordinator prompt

**OPEN.** Filed 2026-11-29 by SF-ROUTINE-PWSH-1. Kind: probe.

> **Open board** | Stage 2: flows | 14 | **SF-ROUTINE-PWSH-PROBE-1** | **Not measured: the new coordinator prompt checks the PowerShell file's SHA256 hash in the cloud and sends no push notification** |

## What it is

SF-ROUTINE-PWSH-1 changed step 3 of the coordinator prompt
(`src/routines/coordinator.prompt.md`). The cloud scheduled task (formerly a
routine) now downloads one pinned PowerShell file and checks its SHA256 hash
with `sha256sum -c -` before it extracts the file. The prompt also forbids a
push notification.

The commands ran on the PC of the session that built the item: the download,
the check and the extract passed, and a wrong hash stopped the chain before
the extract. They did not run in the "Default" cloud environment:

- Whether `sha256sum` and `mktemp` are on PATH there is not measured.
- Whether the cloud scheduled task runs the lines as one Bash command is not
  measured.
- Whether the push rule stops the push notification is not measured.

## What it must prove

- A run of the factory-sandbox coordinator cloud scheduled task with the new
  prompt: its log shows `OK` from `sha256sum -c -`, and
  `Invoke-SfCoordinatorRun` runs with the extracted `pwsh`.
- The same run sends no push notification to the owner's phone.
- The result goes into the Done section, with the date.
