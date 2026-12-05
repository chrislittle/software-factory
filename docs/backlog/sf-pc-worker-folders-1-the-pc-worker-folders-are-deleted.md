# SF-PC-WORKER-FOLDERS-1: the folder of each PC worker stays on the PC after the job ends

**OPEN.** Filed 2026-12-05 by SF-WORKER-START-PC-1. Kind: code.

> **Open board** | Open work | 67 | **SF-PC-WORKER-FOLDERS-1** | **Each PC worker leaves a full clone of the target on the PC, and nothing deletes it** |

## What it is

For each PC worker, the PC command makes a folder with a new clone of the
default branch, the worker's log and its exit code (design section 7, How
the PC command works). The command deletes a folder only before a new
start into the same folder. Nothing deletes the folder of a job that
ended. Over many jobs, the clones fill the storage of the owner's PC.

## What it must prove

- The command deletes the folder of a worker when the job ticket has its
  end record, the job ticket is closed, and no process of that worker
  runs. A test for each condition.
- It never deletes a folder outside the worker root
  (`Get-SfPcWorkerRoot`), and never follows a link out of it. A test.
- A folder that it cannot delete is Not known in the report, never an
  error that ends the run.
- The log of a failed worker stays for a time that the owner can read
  first. Say how long, and why.
- A mutation check for each rule.
