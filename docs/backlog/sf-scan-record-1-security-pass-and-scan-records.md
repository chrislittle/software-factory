# SF-SCAN-RECORD-1: the security pass result and the layer-2 scan record have no fixed form yet

**OPEN.** Filed 2026-11-28 by SF-GUARD-1. Kind: code.

> **Open board** | Stage 1: pieces | 15 | **SF-SCAN-RECORD-1** | **The guard expects a CLEAN verdict for a commit, but no security pass or layer-2 scan writes one yet** |

## What it is

The guard (SF-GUARD-1) accepts a security pass or a layer-2 scan record only
when it is found, its verdict is exactly `CLEAN`, and it is for the head
commit. Nothing defines where these records live or what they hold:

- the security reviewer reports `Security: CLEAN | <n> to fix` in its
  answer, not in a record on GitHub;
- the layer-2 scan is a Claude Security branch scan the owner runs in his own
  session; its record and its commit are not defined.

Define each record (a comment, a file or a check run), who may write it, and
how the coordinator reads its verdict and its commit. A record that anybody
with write access can forge is not proof (the security-review skill, "a forged
signal").

## What it must prove

- A schema or a fixed form for each record, with a sample.
- A test that a record for an older commit, or from a writer that is not the
  reviewer, is not read as CLEAN for the head.
- In the sandbox: a security pass and a scan record are written and read back
  for one pull request.

Changed by SF-RECORD-WRITE-1, 2026-12-05: the security pass now has its
form. The security reviewer posts its own record comment, with
`Verdict: CLEAN` or `Verdict: FIX FIRST` and the record line of its start
record (design section 5, Who writes each record). The security-review
skill gives the same first line. What is left here: the form and the writer
of the layer-2 scan record, and the sandbox run for both records.