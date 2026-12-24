# SF-PC-WORKER-START-TIME-1: on Linux the status script can call a worker that runs not running

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDERS-1. Kind: code.

> **Open board** | Open work | 159 | **SF-PC-WORKER-START-TIME-1** | **On Linux, each process reads another start time for the same worker, so the status and stop scripts can miss a worker that runs** |

## What is wrong

`Select-SfPcWorkerProcess` compares the start time of a process with the one
in `worker.json`, to the tick. Measured on Linux on 2026-12-24: three
processes read the start time of one process that ran, and each got another
value. All three were different from the value that its starter read. Two reads
in one process were equal. macOS and Windows are not measured.

So on Linux `Test-SfPcWorkerProcess` can say false for a worker that runs. The
status script then says `not-running`, and the stop script stops nothing. The
design names Windows or macOS for the PC. The clean-up of the worker folders
does not trust this answer alone (design section 7, How a worker folder goes
away); the status and stop scripts do.

## What it must prove

- A measurement on Windows and on macOS: the start time of one process, read
  from three other processes. The values are in the item.
- `docs/design.md` says which systems the PC part supports, and how it tells a
  worker from another process with the same id on each.
- A test with a real process and its start time from another process: status
  says running, and stop ends it. Where the command cannot tell, the answer is
  Not known.
- The stop never ends a process that is not the worker. A test, and a
  mutation check for each rule.
