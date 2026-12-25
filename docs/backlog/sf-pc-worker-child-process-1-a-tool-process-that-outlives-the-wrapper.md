# SF-PC-WORKER-CHILD-PROCESS-1: a process that outlives the worker process is not seen before the delete

**OPEN.** Filed 2026-12-24 by SF-PC-WORKER-FOLDERS-1. Kind: code.

> **Open board** | Open work | 156 | **SF-PC-WORKER-CHILD-PROCESS-1** | **The clean-up checks only the process that the start script began, not a process that the tool left behind** |

## What is wrong

`worker.json` names one process: the wrapper that the start script began.
The clean-up of the worker folders asks only for that process
(`Get-SfPcFolderProcessProblem`). SF-PC-WORKER-FOLDERS-1 demands that no
process of the worker runs. When the tool started a process that outlives the
wrapper, for example a server, the command does not see it.

The effect, traced in the code and not measured in a run: the clone goes while
that process can still use it. On a system that refuses the delete of an open
file, the report says Not known. Such a process can also put a link in the
path between the check for a link and a delete call (design section 7, How a
worker folder goes away).

PowerShell 7 gives a process a `Parent` property (read on Linux on
2026-12-24). It is not yet known if it still helps when the wrapper, which is
the parent, has ended. So the command has no measured answer.

## What it must prove

- `docs/design.md` says how the command knows the processes of a worker, for
  example a group that the start script makes and that ends with the wrapper.
  The facts about Windows come from its documentation or a measurement.
- A test with a real child process that outlives its wrapper: the folder
  stays, or the child ends first.
- When the answer is Not known, the folder stays. A mutation check for each
  rule.
