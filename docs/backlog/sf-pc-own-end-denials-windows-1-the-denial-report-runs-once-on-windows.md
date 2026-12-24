# SF-PC-OWN-END-DENIALS-WINDOWS-1: no run on Windows proves the report of the denied commands

**OPEN.** Filed 2026-12-24 by SF-PC-OWN-END-DENIALS-1. Kind: sandbox run, on the PC.

> **Open board** | Open work | 152 | **SF-PC-OWN-END-DENIALS-WINDOWS-1** | **The report of the commands that Claude Code denied an ended PC builder ran on Linux only** |

## What it is

The PC part of the factory runs on Windows. The tests of
SF-PC-OWN-END-DENIALS-1 ran on Linux. These things can differ on Windows:
the read of a junction as a link, the new name of a folder that a process
holds open, and the delete of a clone with read-only files.

## What it must prove

- `PcWorkerStart.Tests.ps1` passes on Windows (SF-CI-WINDOWS-1, or a run on
  the PC). The link tests make a junction for a folder there.
- In `factory-sandbox`, on the PC: a Claude Code builder that was denied a
  command posts its own end record. The next PC run names the tool and the
  command. The run after it does not.
- The job ticket holds no word of the denied command.
- A second start into the same worker folder: the line of the first worker
  shows one time, and the new worker starts.
