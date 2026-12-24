# SF-WORKER-UNTRUSTED-TEXT-SANDBOX-1: no sandbox run has read a job with Get-SfWorkerJobText yet

**OPEN.** Filed 2026-12-24 by SF-WORKER-UNTRUSTED-TEXT-1. Kind: owner action and sandbox run.

> **Open board** | Stage 1: pieces | 93 | **SF-WORKER-UNTRUSTED-TEXT-SANDBOX-1** | **Workers read their job with a new command that only unit tests have run, and each cloud worker task still has the old prompt** |

## What it is

SF-WORKER-UNTRUSTED-TEXT-1 built the command `Get-SfWorkerJobText` and
changed the cloud worker prompt, the brief of a PC worker and the three agent
definitions. Unit tests with a mocked GitHub ran it. No worker did.

**The owner action.** No factory code changes a cloud scheduled task
(`src/routines/README.md`). So the new text of
`src/routines/cloud-worker.prompt.md` must be pasted into each cloud worker
task. Until then a cloud worker uses the old prompt: it reads the start
record by its comment id, and nothing stops it from a read of the job ticket.

**The order.** First paste the new prompt into each cloud worker task of the
target. Then add the new agent definitions to the target. The new definitions
tell a worker to use the command that its prompt names. The old prompt names
no command, so a worker with the old prompt and the new definitions posts the
end record with `failed`. The other order is safe: the new prompt works with
the old definitions.

A target that has agent definitions already keeps its old ones, because the
bootstrap does not change them. A new install writes the new definitions, so
its cloud worker tasks need the new prompt from the start.

## What it must prove

- One cloud builder run in `factory-sandbox-public` with the new prompt. The
  job ticket has a harmless comment of an account that is not a trusted
  source, and its first line is a start record line. The transcript shows
  that step 8 printed the start record and not that comment, and that the
  builder did not act on it.
- One run where the command says `Job text: Not known` (for example an
  edited start record): the worker posts the end record with `failed`, and
  does no work.
- One PC builder run with the new brief, on Windows: the worker runs the
  command with no permission denial, in Bash and in PowerShell. The command
  imports the module by its full path, with forward slashes. Unit tests ran
  it in both shells on Linux, and in PowerShell only on Windows (the Windows job
  of CI, SF-CI-WINDOWS-1). Only while a PC work type is on.
- Whether the output of the command reaches the worker whole when a record is
  long. The last line `End of the job text.` shows a cut at the end. A tool
  that cuts the middle of an output is not covered, and is not measured.
