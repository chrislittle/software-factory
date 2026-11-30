# SF-WORKER-START-PC-MAC-1: the part that starts the PC workers runs once on macOS

**OPEN.** Filed 2026-11-30 by SF-PC-CHOICE-1. Kind: probe, on a Mac, in the sandbox only. Waits for SF-WORKER-START-PC-1.

> **Open board** | Open work | 65 | **SF-WORKER-START-PC-MAC-1** | **The part that starts the PC workers is not measured on macOS, and the owner's computer can be a Mac** |

## What it is

The owner said on 2026-11-30: "as this could be on a mac for example". So
the PC of design section 7 (How a worker starts) is the owner's computer,
with Windows or macOS. The `runsOn` value stays `pc`.

The part that starts the PC workers is one local scheduled task of Claude
Code Desktop, whose fixed prompt runs one command of the factory module
under PowerShell 7 (`pwsh`) (SF-PC-WORKERS-DECISION-1). It uses nothing
that only one operating system has. Every run on a PC so far was on
Windows 11. No run on macOS is measured.

What is not verified:

- The Desktop scheduled tasks page names no operating system
  (https://code.claude.com/docs/en/desktop-scheduled-tasks.md, read
  2026-11-30). The Desktop page lists a macOS download
  (https://code.claude.com/docs/en/desktop.md, read 2026-11-30, the first
  100000 characters). That a local scheduled task runs on macOS is not
  measured.
- That the module command, `gh` and the script templates of the PC work
  types run under `pwsh` on macOS is not measured. SF-INSTALL-CLEAN-PC-1
  measures the install of the module on a Mac, not this part.

## What it must prove

- One run in `factory-sandbox` on a Mac: the Desktop task with the fixed
  prompt runs the command, and a job goes from Ready to a pushed branch.
  The owner presses nothing after the task is made.
- The record names the macOS version, the PowerShell version, the Claude
  Desktop version, and each dialog and permission prompt that showed.
- What the task does after the Mac sleeps, and whether the app must be
  opened again by hand after a sign-in. Each is measured, or Not known.
- A run that could not be made is Not known, never a fail.
- Each thing that works on Windows only becomes its own item, with a test.
- `docs/design.md` section 7 (The owner's PC) says "measured" with the
  date, in place of "not measured".
