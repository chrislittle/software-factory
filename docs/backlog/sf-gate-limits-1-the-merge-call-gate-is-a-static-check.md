# SF-GATE-LIMITS-1: the coordinator's merge-call gate is a static check, and its known limits are not closed

**OPEN.** Filed 2026-11-29 by SF-COORDINATOR-GUARD-1 (review round 4). Kind: code.

> **Open board** | Open work | 93 | **SF-GATE-LIMITS-1** | **The merge-call gate catches a plain merge call, but some ways to run code from a script block are not checked** |

## What it is

`tests/unit/_NoMergeCallGate.ps1` (SF-COORDINATOR-GUARD-1) reads the
coordinator's source and refuses a merge call, a method other than GET,
POST, PATCH or DELETE, and the known ways to run code built at run time.
Four reviews found ways around earlier versions. Its header says what it
is: a static check that catches a plain or accidental merge call. It cannot
prove that hostile code never merges. The controls that hold against
hostile code are the independent review of each change, the merge identity,
and the guard at the merge command.

Known limits, found in round 4 and not closed:

- An assignment of a script block to a member whose type is a delegate
  (`$object.Callback = $sb`) is not refused. PowerShell turns the script
  block into the delegate, and the object can run it later. No type the
  coordinator uses today has such a member (not verified for every type).
- The delegate rule reads the overloads of a fixed set of types by
  reflection. A listed method name on another type, with a delegate
  overload, is not checked.

## What it must prove

- A planted test for each limit above that the gate then refuses, and a
  mutation for each new rule; or a decision in this file that a limit stays,
  with the reason.
