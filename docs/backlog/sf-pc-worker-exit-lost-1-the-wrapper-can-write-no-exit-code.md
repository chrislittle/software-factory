# SF-PC-WORKER-EXIT-LOST-1: the wrapper of a PC worker can write its exit code late or never

**OPEN.** Filed 2026-12-24 by SF-PC-SESSION-VARIABLE-FLAKE-1. Kind: code.

> **Open board** | Open work | 147 | **SF-PC-WORKER-EXIT-LOST-1** | **The script around a PC worker writes no exit code when it cannot write the log, and waits while a process of the worker holds the output open** |

## What is wrong

The wrapper (`Get-SfPcWorkerWrapperText`,
`src/SoftwareFactory/Private/external/PcWorkerProcess.ps1`) writes `exit.json`
when the tool ends. Two cases were made on purpose on Linux on 2026-12-24:

- **`worker.log` cannot be written.** The run of the tool throws, and the catch
  writes to the same `worker.log`. That throws too, so the wrapper ends
  before the line that writes `exit.json`. In the test a folder had the name
  `worker.log`. A file that another program holds on Windows is a possible
  real case, and it is not measured. The status script then says "The worker process
  ended, and it wrote no exit code." The real reason is lost:
  only the error output of the wrapper names it, and no part keeps that.
- **A process that the tool started holds the output open.** The tool ended
  with exit code 0, and a process that it started slept for 40 seconds. After
  20 seconds the wrapper still ran and had written no `exit.json`. The status
  script reads such a worker as running until that process ends.

## What it must prove

- A test: with a `worker.log` that cannot be written, `exit.json` is there,
  with a code that is not 0.
- A decision, written in design section 7: what the status of a worker is
  when its tool ended and a process of the tool still runs. A test holds it.
