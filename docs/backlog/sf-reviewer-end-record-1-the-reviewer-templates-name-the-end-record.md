# SF-REVIEWER-END-RECORD-1: the reviewer templates do not say to post the end record when no verdict can be written

**OPEN.** Filed 2026-11-29 by SF-STEP-INPUT-1. Kind: code.

> **Open board** | Open work | 93 | **SF-REVIEWER-END-RECORD-1** | **A reviewer that stops with no verdict leaves its job waiting with no end** |

## What it is

SF-STEP-INPUT-1 reads the state of a reviewer and a security reviewer from
its start record, its verdict record and its end record (design section 5,
How the coordinator reads a job). The verdict record on the start commit
ends the reviewer. The start record gives every worker its end record line,
and the bootstrap's builder template says to post it.

The reviewer and security reviewer templates
(`src/SoftwareFactory/Templates/bootstrap/agents/`) do not say to post an
end record with `failed` when the reviewer cannot write a verdict. Then the
reviewer reads as running, and the job waits at Review with no end, until
SF-WORKER-TIME-LIMIT-1 makes a worker past its time limit read as failed.
SF-RECORD-WRITE-1 decides who posts the verdict record; this item adds the
end record to the same templates.

## What it must prove

- The reviewer and security reviewer templates say to post the end record
  with `failed` when no verdict can be written, and a test holds the words
  to the start record's line (`New-SfWorkerEndLine`).
- A Pester test: a reviewer's end record `failed` with no verdict makes the
  job wait for the owner with "The reviewer stopped and wrote no verdict on
  the head commit."
