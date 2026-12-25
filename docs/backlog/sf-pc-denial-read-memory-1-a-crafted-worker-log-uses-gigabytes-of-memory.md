# SF-PC-DENIAL-READ-MEMORY-1: a crafted worker log uses gigabytes of memory in the PC command

**OPEN.** Filed 2026-12-24 by SF-PC-OWN-END-DENIALS-1. Kind: code.

> **Open board** | Open work | 153 | **SF-PC-DENIAL-READ-MEMORY-1** | **A crafted worker.log of 8 MB uses 2 to 3 GB of memory in the command that starts the PC workers** |

## What it is

`ConvertFrom-SfPcWorkerDenials` parses the JSON result in `worker.log` with
`ConvertFrom-Json`. That makes an object for each value. The review of
SF-PC-OWN-END-DENIALS-1 measured 1.9 to 3.4 GB of memory for a crafted log of
8.3 MB. The status script had this cost in its own process. Now the command
reads logs in its own process too, before the starts. A PC with too little
memory could then start no worker.

A smaller size limit for one line is not known to be safe. Each denial holds
the whole input of the tool, for example the text of a file. No source gives
that input a limit. A smaller limit could make a true denial Not known.

## What it must prove

- A read of a crafted log of 8 MB stays under a stated limit of memory, for
  example with a reader that keeps only `type`, `tool_name` and `command`.
- The denials of each log in `PcWorkerScript.Tests.ps1` stay the same.
- A log that the reader refuses is Not known, never "no denials".
