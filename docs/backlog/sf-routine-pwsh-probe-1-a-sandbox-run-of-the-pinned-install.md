# SF-ROUTINE-PWSH-PROBE-1: a factory-sandbox run proves the pinned PowerShell install and the push rule of the coordinator prompt

**DONE 2026-11-29.** PR: fix/sf-routine-pwsh-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-ROUTINE-PWSH-PROBE-1** | 2026-11-29. **The pinned PowerShell install and the push rule work in the cloud** |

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

## Done (2026-11-29)

Measured by the coordinating session at 22:31 UTC, with the new prompt
loaded into the factory-sandbox coordinator cloud scheduled task (formerly a
routine) before this branch merged. The session started the task twice at
the same moment, on job ticket 41 at Ready.

- Both run logs show `command -v pwsh` found nothing, then the pinned chain
  ran as one Bash command and `sha256sum -c -` printed `OK`. Both ran
  `Invoke-SfCoordinatorRun` with the extracted `pwsh`.
- Neither run called the push notification tool. Earlier the same evening,
  with the old prompt, both runs had sent one.
- One run moved job 41 from Ready to Building and posted one start record.
  The other answered "another coordinator run holds the lock. It did
  nothing." Two claims were posted 4 seconds apart, and one release.
- The review round of SF-ROUTINE-PWSH-1 added one test that holds every line
  of the chain, the random folder and every `&&` link. The two mutations the
  review found (a fixed folder, a missing `&&` after the extract) now fail it.
