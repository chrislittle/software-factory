# SF-START-RECORD-EDIT-1: an edited start record still counts as the coordinator's words

**OPEN.** Filed 2026-12-24 by the review of SF-WORKER-TIME-LIMIT-1 (it was there before that branch). Kind: code.

> **Open board** | Open work | 60 | **SF-START-RECORD-EDIT-1** | **Somebody who edits a start record changes what the factory reads for its worker, and the coordinator does not see it** |

## What it is

`Get-SfJobWorkers` reads each start record from a coordinator source. An edit
keeps the author and the id of a comment. For an end record, the function
compares `updated_at` with `created_at`, and an edited one makes the state of
the workers Not known. For a start record it makes no such check.
`Get-SfWorkerJobTextAnswer` does: "The start record was edited after the
coordinator wrote it." So two readers of one record do not agree.

An account that can edit the comments of the target can then change the kind,
the round, the start commit or the work type of a worker that runs.
Since SF-WORKER-TIME-LIMIT-1 the work type also selects the time limit: an
edited work type gives the worker the limit of another entry, or the default
limit when no entry has it.

**Proof** (a run of the module on 2026-12-24, with no GitHub): one start
record with `created_at` 12:00 and `updated_at` 12:30, and its type changed
from `claude-code-pc-builder` to `copilot-coding-agent`. `Get-SfJobWorkers`
answered Known, with one running worker of the type `copilot-coding-agent`.

## What it must prove

- First a measurement in the sandbox: a start record that nobody edited has
  the same `created_at` and `updated_at`, also when the coordinator is a
  cloud scheduled task (SF-FOOTER-EDIT-PROBE-1 asks the same for a footer).
- A test: an edited start record makes the state of the workers Not known,
  and the job waits for the owner with a reason that names the record.
- A test for each other reader of `Get-SfJobWorkers`: the command on the PC
  and the start of a cloud worker start nothing and stop nothing for it.
- A mutation of the check that a test catches.
