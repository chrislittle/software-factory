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

Known limits found in round 5 (each needs deliberate code; none is in the
coordinator today):

- An index expression whose index is not a constant (for example
  `$o.PSObject.Properties[('Mod' + 'ule')]`) gets past the blocked-name
  rule; the reviewer ran it through to a merge body. Real code indexes
  with variables everywhere, so a one-line refusal is not possible.
- `PSObject.Properties`: real code reads `$Read.PSObject.Properties['Title']`
  (CoordinatorRun.ps1), so `PSObject` cannot be a blocked name in one line.
- A write through `-ErrorVariable` is not counted as a second write of a
  block variable. It holds error records only.
- A hashtable cast to a .NET type that runs code when it is made.
- `System.IO.File::WriteAllText` with a path from a variable (the REST
  boundary writes its temporary body file this way).

Known limits found in the round-5 re-review (deliberate code only):

- The cast rule reads only `[T]$x`. The `-as` operator (`$sb -as
  [System.Func[object]]`, `$t -as [type]`) makes the same delegate or type
  and is not checked.
- The drive-string rule reads constant strings only. A string built from
  parts (`('func' + 'tion:Get-SfX')`) gets past it. With Remove-Item, this
  removes a function; it does not run a merge.
- The exemption of Invoke-SfGitHubRest and Invoke-SfGitHubCall covers their
  whole bodies, so a literal block written inside them is exempt too. A
  change to those two functions relies on the review and on
  GitHubRest.Tests.ps1.

Closed in round 5 with a one-line rule each: a switch clause that is not a
constant or a literal script block, `$Host`, a cast to a delegate or a
script block, and a string that names the `function:` or `alias:` drive
(so `Remove-Item` on `function:` is a finding).

## What it must prove

- A planted test for each limit above that the gate then refuses, and a
  mutation for each new rule; or a decision in this file that a limit stays,
  with the reason.

Found again by SF-SECURITY-REVIEW-1 (SR-08, SR-11), 2026-11-29: the review says a token that cannot merge closes this for certain, and a source scan helps only against accidents. The token rule is SF-MERGE-IDENTITY-BYPASS-1 (`docs/reviews/2026-11-30-security-and-engineering-review.md`).
