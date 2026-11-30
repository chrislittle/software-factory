# SF-COORDINATOR-GUARD-1: the coordinator gives the guard its merge proof, and names the merge command when the guard allows the merge

**DONE 2026-11-29.** PR: feat/sf-coordinator-guard-1.

> **Open board** | Closed since this list was last checked | 1 | **SF-COORDINATOR-GUARD-1** | 2026-11-29. **At CI the coordinator builds the merge proof and asks the guard; on an allow the job waits at CI, and the status comment names the merge command and the commit** |

## What it is

Design section 5, Merging and Who makes the merge call. SF-COORDINATOR-1
built the run: when the step table asks the guard, the run calls
`Test-SfMergeAllowed`. It gives the guard no proof yet (the proof is null),
so the guard refuses as Not known and the job waits for the owner. Nothing
merges.

SF-MERGE-PROOF-1 builds the merge proof writer. This item joins it to the
run (`Get-SfCoordinatorGuardDecision` in
`src/SoftwareFactory/Private/coordinator/CoordinatorRun.ps1`).

The item first also asked for the merge call by the coordinator when the
settings file says `mergeCall: coordinator-routine`. The build brief of
2026-11-29 took that out: a cloud scheduled task's safety check refused the
routine merge call (measured, SF-ROUTINE-PROBES-1, probe 3), and the
coordinator's trusted identity is shared with other cloud scheduled tasks
until SF-COORDINATOR-SOURCE-1 and SF-VERDICT-SOURCE-1 close. The
coordinator keeps that call refused, and says so. SF-COORDINATOR-MERGE-1
holds the merge call by the coordinator.

## What it must prove

- A Pester test: the proof the run gives the guard is the writer's document
  for the head commit, and an allow for another commit merges nothing.
- A Pester test: with `mergeCall` other than `coordinator-routine`, a job the
  guard allows waits at CI and no merge call is made.
- A Pester test: each refusal of the guard reaches the status comment, and
  Not known stays Not known.
- A kill-resume test at each write, and a test that no code path in the
  coordinator makes a PUT.
- A mutation for each rule.

## Done (2026-11-29)

**What changed.**

- `Get-SfCoordinatorGuardDecision` builds the merge proof with the merge
  proof writer (`Get-SfMergeProofJson`) for the job's pull request and the
  job ticket, and gives it to the guard (`Test-SfMergeAllowed`). There is no
  second proof builder, and no guard refusal changed.
- `Resolve-SfCoordinatorGuardStep` runs the step table again with the
  decision. A decision whose head commit is not the head commit of the job
  read is stale: the run writes nothing, and the next run asks again.
- The run asks the guard before the claim too. The guard only reads, so a
  job whose status comment already shows the guard's answer gets no lock
  comment in each hourly run.
- `Get-SfCoordinatorMergeCall` no longer gives `allowed` for any setting:
  `owner-command` and `not-decided` give `owner-command`; `azure-functions`
  gives `not-allowed`; `coordinator-routine` gives `refused`; anything else
  gives `not-known`.
- The step table, with `owner-command` and an allow: the job waits at CI
  with no `factory:needs-owner` label, and the reason names the full commit
  and `tools/Merge-SfJob.ps1 -Repository <o>/<r> -Job <n> -PullRequest <p>`.
  A needs-owner label would make the guard of the merge command refuse
  ("The job waits for the owner."), so the label is not set. The session
  chose this (option 1 of three) on 2026-11-29.
- The step table, with `refused` and an allow: the job waits for the owner,
  and the reason says the coordinator does not make the merge call and
  tells the owner to set `mergeCall` to `owner-command`.
- `Get-SfGuardRefusalWords`: a refusal's reason is "The guard refused the
  merge." and each reason's text in the guard's order. The job-status reason
  holds at most 1000 characters; a real refusal can hold more. The words
  keep the whole reasons that fit, then say how many more the guard gave.
  Before, a long refusal made the status comment unwritable, and the job
  waited for the owner with no reason.
- The job read gives the step table the repository for the command.
- The `merge` action still throws in the coordinator. Only the merge command
  calls `Invoke-SfGitHubMergeCall`.
- `docs/design.md` section 5: the step table row for CI, a new part "How the
  coordinator asks the guard", and "Who makes the merge call". README.md and
  `src/routines/README.md` say the same.

**Tests.** `tests/unit/StepTable.Tests.ps1`: the owner-command allow (no
label, the command and the full commit), four ways the command cannot be
named, the refused allow, the long refusal (two tests) and the refusal
words. The old test "a guard reason too long for the status comment" was
rewritten to the new rule, with a comment that says why.
`tests/unit/Coordinator.Tests.ps1`: the merge-call map for six settings; the
writer is called for the repository, pull request 11 and job 7, and the guard
reads its document as it is; an owner-command allow through the run, with
`Invoke-SfGitHubMergeCall` mocked to throw and asserted never called; eight
refusals of the real guard on the schema's own sample proof (five refused,
three Not known), each reason in the guard's own words; no proof at all; a
moved head before the claim and after it; no claim when the status already
shows the allow; a writer that throws; the refused allow; the job read names
the repository; and a code-only check that no coordinator file calls the
merge call or sends a PUT. Kill-resume: a life with a proof the guard allows,
stopped before each of its 19 writes, and each of its 13 writes with no lock,
ends with the same labels and status and no merge call. The existing lives
now build the proof with the real writer against the model of GitHub, which
holds no proof: they end at the guard's Not known, as before.

**Mutation checks.** 18 applied, 18 caught. Each was applied once (its text
found), its test file run in a child process with a 15-minute limit, and
the file restored in a `finally`; `git status` showed no source change after.

- M01 to M03: the merge-call map gives `allowed` for not-decided, `allowed`
  for coordinator-routine, `not-allowed` for owner-command.
- M04: the owner-command allow waits for the owner (adds the label).
- M05: the repository check of the command removed.
- M06: the refused branch removed (the merge step comes back).
- M07, M08: the reason limit removed; the one-reason word made plural.
- M09: the proof null again (the old code); M10: the wrong job ticket to the
  writer; M17: the wrong pull request to the writer.
- M11: the stale check removed; M13: the stale stop before the claim
  removed; M14: the stale stop after the claim removed.
- M12: the guard not asked before the claim.
- M15, M18: the repository left out of the job read.
- M16: the `merge` action makes the merge call in place of the throw.

**Sandbox.** Not proven in `factory-sandbox`. On 2026-11-29 no job ticket in
`factory-sandbox` was at CI; the one open job (issue 41) was at Building, with
no builder end record and no trusted SHIP. Reaching CI needs the builder, the
review probe cloud scheduled task (disabled, run only by the session) and CI
runs. SF-COORDINATOR-GUARD-SANDBOX-1 holds that proof. This item is proven
by tests only.

**Filed for what is left.**

- SF-READY-TO-MERGE-1: the app's Your actions does not list a job the guard
  allowed, because that job has no needs-owner label. It needs a structured
  field in the status comment (a job-status schema change).
- SF-COORDINATOR-MERGE-1: the coordinator makes the merge call when the
  settings say `coordinator-routine`.
- SF-COORDINATOR-GUARD-SANDBOX-1: the guard step on a real job in
  `factory-sandbox`.
- SF-OWNER-WAIT-REASON-1 was open before: a stop between the needs-owner label
  and the status write at the guard step loses the guard's reason. The guard
  now runs on real proofs, so this case is more likely. It stays its own item.

**Review round 1 (independent review of d5889b0: FIX FIRST).**

- MUST FIX, the extra reads were not filed. The coordinator asks the guard
  in every run for each job at CI with a passed `CI result` and a SHIP. A
  skip is not safe on what the status comment stores: the pause, the
  release stop, the CI result on main and the records change with no new
  commit, and a skipped refusal could keep a job waiting after its cause is
  gone. So the run keeps asking. A new test in `MergeProof.Tests.ps1` counts
  the cost: 18 GitHub calls with one workflow file. The `SweepStride`
  comment said that 10 jobs fit "well inside" the time limit; it now says
  that this is not known, and why. `docs/design.md` says the cost. Filed:
  SF-GUARD-READ-COST-1.
- Note 1: the gate that no coordinator code makes the merge call was a text
  match on seven files. It is now an AST walk
  (`tests/unit/_NoMergeCallGate.ps1`, `tests/unit/CoordinatorNoMerge.Tests.ps1`)
  from the coordinator's files and `MergeProofGitHub.ps1` through every
  function they call (more than 60). It refuses `Invoke-SfGitHubMergeCall`,
  `Invoke-SfJobMerge`, text run as code, web calls and `gh` outside the REST
  boundary, a string that is a banned name or PUT, and any `-Method` of
  `Invoke-SfGitHubRest` or `Invoke-SfGitHubCall` that is not one constant
  GET, POST, PATCH or DELETE (a variable, parts, a splat or no `-Method`
  fail closed). A call through a variable fails closed unless the variable
  only ever holds a script block of the same function. 19 planted examples,
  one clean world, a walk that does not reach an unused helper, a comment,
  and the merge command's own call show each rule works.
- Note 2: before the 1000-character cut, the Not known reasons now go first,
  so the reason that makes the job wait for the owner is never cut. Two
  step-table tests and the refusal-words test.
- Note 3: filed SF-GUARD-STALE-LOOP-1 (a pull request head that lags the
  branch makes every run write nothing, with no count).
- Note 4: the app's Settings screen said "The coordinator, as a cloud
  scheduled task" for a `coordinator-*` merge call. It now says the
  coordinator refuses that call, so a job the guard allows waits for the
  owner. A node test in `app-console.test.js`.

Mutation checks of this round: 12 applied, 12 caught. R01 the Not known
order removed; R02 to R07 each rule of the gate off (the string rule, the
method set, the walk, the splat, a call through a variable, a variable given
something else); R08 the `merge` action makes the merge call; R09 a writer
read sent as PUT; R10 the merge command called two functions away from the
roots (in `New-SfMergeProof`); R11 the old app words; R12 one more writer
read (the count test). `git status` was clean after.

**Review round 2 (re-review of ea1e4b5: FIX FIRST).**

- MUST FIX: code built from strings and run passed the gate with no
  finding, while this section said the gate refuses text run as code. The
  reviewer's forms: `[scriptblock]::Create(...).Invoke()`, `Invoke-Command`
  with a created script block, `$ExecutionContext.InvokeCommand.InvokeScript`,
  `(Get-Command ...).Invoke()`, `Get-Command ... | ForEach-Object Invoke`,
  and `. ./other.ps1`. The gate now also refuses, and fails closed on:
  - a method call named Invoke, InvokeReturnAsIs, InvokeWithContext,
    InvokeScript, NewScriptBlock, AddScript, AddCommand, BeginInvoke,
    GetSteppablePipeline or GetNewClosure, and a method name that is not a
    constant;
  - `Create` on the script block or PowerShell type, by any type name;
  - any read of `.InvokeCommand`, and any use of `$ExecutionContext`;
  - Invoke-Command, Start-Job, Start-ThreadJob, Invoke-Item, Add-Type,
    Import-Module and New-Module (with their aliases);
  - ForEach-Object with no script block, unless its member is one constant
    name that is not one of the methods above. The real code reads a
    property this way (`ForEach-Object Verdict` in `Get-SfJobRecord`,
    `ForEach-Object Value` in `Get-SfJobTicketItemPath`, `ForEach-Object Id`
    in `Get-SfCiResultJobState`). This round said the rule was "narrowed to
    that form and no further". That was false: the rule took the first
    argument that was not a parameter, so `ForEach-Object -ArgumentList 'a9'
    Invoke` passed (re-review of 264a26c, round 3 below);
  - any dot-sourcing, and a script or a program called by its path.
  Each of the reviewer's forms, and 13 more, is a planted test that must be
  caught. The reviewer's own file of forms gives a finding for each. No real
  coordinator code trips the gate.
- README: the line about the merge command now says it is named only when
  `mergeCall` is `owner-command` or `not-decided`.

Mutation checks of this round: 12 applied, 12 caught (each restored, `git
status` clean after). S01 dot-sourcing; S02 a call by path; S03
Invoke-Command; S04 the job cmdlets; S05 the ForEach-Object rule; S06 a run
method as a ForEach-Object member; S07 the run methods; S08 Create; S09 a
method name that is not a constant; S10 `.InvokeCommand`; S11
`$ExecutionContext`; S12 AddScript. On the first run S10, S11 and S12
survived, because each planted form was also caught by another rule; a
planted form for each rule alone was added, and the second run caught all 12.

**Review round 3 (re-review of 264a26c: FIX FIRST).**

- MUST FIX: 20 of 27 bypass forms passed the deny-list gate, and 5 of them
  ran a stub merge in pwsh: a ForEach-Object with a parameter before the
  member, a script block read from `.ScriptBlock` and run through `.ForEach`,
  `.Where`, Where-Object, Sort-Object, Select-Object or Measure-Command, an
  alias, the `function:` drive, a child shell, and a .NET process start.
  A deny-list cannot win in PowerShell. The gate
  (`tests/unit/_NoMergeCallGate.ps1`) is now an allow-list that fails closed,
  for every function it reaches and for the top-level code of every file
  that holds one (a deny-list round skipped top-level code):
  - a command must have a bare constant name, and be a module function that
    is not a merge function (an explicit list and a name pattern), one of 14
    built-in cmdlets the coordinator uses today (no alias), or gh in the REST
    boundary file; an & or . call must be of a literal script block, or of a
    variable that only ever holds one;
  - ForEach-Object, Where-Object, Sort-Object, Select-Object, Group-Object
    and Measure-Object take only constants, literal script blocks, and
    literal tables and lists of those; a variable may go only to the count
    parameters of Select-Object; ForEach-Object takes literal script blocks,
    or one property name alone that is not a method that runs code;
  - an instance method must be one of 30 the coordinator calls today; a
    method that runs code (Invoke and its kin, Create, AddScript, Start and
    the rest) is never allowed; `.ForEach` and `.Where` take only one literal
    script block;
  - a static call or static member must be on one of 27 types the
    coordinator uses today;
  - no member read named ScriptBlock, InvokeCommand, Module, SessionState or
    ExecutionContext, no member or method name that is not a constant, no
    `$ExecutionContext`, and no variable on the `function:` or `alias:`
    drive;
  - the rules of the earlier rounds for `-Method`, splats and strings stay.
  A test proves that every entry of each list is used by the code the gate
  reads, so a list holds no spare entry. Another proves that the cmdlet list
  holds no alias and the method list no method that runs code. A planted
  `Get-Process` proves a new cmdlet is a finding. Every earlier planted case
  stays, with its words changed to the new messages. The reviewer's forms
  are planted cases. In all, 75 planted cases must be caught, and all are.
  Every real coordinator file, the merge proof writer and the 165 functions
  they reach pass the gate. One rule narrowed for real code: the REST
  boundary's `& gh` call is allowed in that file only.
- This round said the gate proves that no reachable code "runs code built
  at run time". That was false (round 4 below found five more ways); round
  4 states the scope.
- The Done text of round 2 said the ForEach-Object rule was "narrowed to
  that form and no further". That was false, and round 2 now says so.
- The REST boundary allows a POST to any repository path, including the
  path of GitHub's merge-a-branch call (not verified). That gap was already
  filed as SF-REST-POST-PATHS-1 (by SF-COORDINATOR-1), so this branch files
  no second item.

Mutation checks of this round: 25 applied, 25 caught (each restored in a
`finally`; `git status` clean after). A01 any command allowed; A02 a spare
cmdlet on the list; A03 a module merge function allowed; A04 the merge name
pattern off; A05 any & or . call allowed; A06 the ForEach-Object rule off;
A07 a positional script-block argument from a variable allowed; A08 a
colon argument from a variable allowed; A09 the methods that run code
allowed; A10 any static call type; A11 `.ForEach` and `.Where` with any
argument; A12 any method; A13 the blocked members; A14 any static member
type; A15 the `function:` and `alias:` drives; A16 `$ExecutionContext`; A17
top-level code not read; A18 the `-Method` rule; A19 splats; A20 the
strings; A21 a member name that is not a constant; A22 a method name that is
not a constant; A23 gh outside the boundary; A24 a root file that defines a
merge function; A25 a spare method on the list. On the first run A08
survived: every planted case gave the variable after a space, which the
positional rule catches; a planted case with a colon was added, and the
second run caught all 25. One check is not mutated: the rule that a command
name is a bare constant. The parser never gives a command a first element
that is not a bare word, except after & or ., which A05 covers.

**Review round 4 (re-review of 0dacfe2: FIX FIRST).**

Scope, as the gate's header now says it: this is a static check of the
coordinator's source. It catches a plain or accidental merge call and the
known ways to run code built at run time. It cannot prove that hostile code
never merges: PowerShell has too many ways to run code. The controls that
hold against hostile code are the independent review of each change, the
merge identity, and the guard at the merge command.

- MUST FIX: real module code passed with no finding and ran a stub merge:
  `$MyInvocation.MyCommand | ForEach-Object Module | ForEach-Object
  ExportedFunctions`, then `ForEach-Object ScriptBlock`, then `Add-Member
  -MemberType ScriptMethod` and a call of the new method. ScriptProperty,
  Regex Replace with a script block (it becomes a delegate), and `& $v` for
  a loop variable, a parameter, a `[ref]` write and a branch assignment
  also passed. The gate now checks argument kinds:
  - each of the 14 cmdlets takes only the parameters `src/` uses today,
    and positional arguments only where `src/` uses them
    (`$script:SfGateCmdletParams`; Add-Member takes only `-NotePropertyName`
    and `-NotePropertyValue`); a switch is read from the cmdlet's own
    metadata;
  - the blocked names (ScriptBlock, Module, SessionState, InvokeCommand,
    ExecutionContext, ExportedFunctions, ExportedCommands, MyCommand) are
    refused as a member, as a ForEach-Object property, and as any string;
  - `$MyInvocation`, `$PSCmdlet`, `$ExecutionContext` and `$args` are
    refused;
  - a method with a delegate overload, found by reflection over the
    objects the coordinator uses and the listed static types (today:
    Replace), takes only constants, plain casts and listed variables (the
    list is empty: today's code passes only constants);
  - static calls are an allow-list of type and method (30 pairs), so
    `System.IO.File` allows only ReadAllText and WriteAllText. WriteAllText
    is used by the REST boundary for its temporary body file; the header's
    "does not prove" names it;
  - `& $v` and `. $v` only for a variable assigned exactly once, from a
    literal script block, as a direct statement of a block that also holds
    the call, before the call, with no other write (no parameter, foreach
    variable, `[ref]`, `++`, scope prefix). The rule asked for "the top
    level of the function"; two real calls in the step table (`& $cut`,
    `& $mainAnswer`) assign their block inside an `if` or a `switch` case
    that also holds the call, so the rule takes the block that holds the
    call, which still refuses the reviewer's branch form. A `[scriptblock]`
    parameter of such a block may be called inside it only when every call
    of the block passes a literal script block in that place (the `$try`
    pattern of `MergeProofGitHub.ps1`).
- A hole of the same kind found in this round and closed: `-replace` runs a
  script block given as its replacement, and `-split` one given as its
  separator. Their right side now takes only constants, strings, plain
  casts and listed variables.
- Known limits, not closed, filed as SF-GATE-LIMITS-1: an assignment of a
  script block to a member of a delegate type, and a listed method name
  with a delegate overload on a type the reflection does not read.
- Tests: every allow-list is checked for spare entries (each cmdlet, each
  cmdlet parameter, each method, each static call, each type, each
  delegate variable); 31 new planted cases, the reviewer's forms among
  them (106 in all); every real coordinator file passes.

Mutation checks of this round: 21 applied, 21 caught (each restored in a
`finally`; `git status` clean after). B01 the cmdlet parameter rule; B02
the positional rule; B03 a spare parameter; B04 a blocked ForEach-Object
property; B05 a blocked name as a string; B06 the automatic variables; B07
the delegate argument rule; B08 the delegate reflection; B09 the static
call pairs; B10 one write only; B11 the block that holds the call; B12
before the call; B13 the scope prefix; B14 a foreach write; B15 a
parameter write; B16 a `[ref]` write; B17 `++`; B18 the `$try` literal
argument; B19 the `$try` parameter type; B20 the `-replace` and `-split`
rule; B21 a spare cmdlet. On the first run B14 survived (no planted case
had a block variable that a foreach also wrote; one was added), B08 broke
the whole file (an empty set came back as nothing; the function now keeps
it a set, with a test), and one check survived because another check
always covered it, so it was removed. The second run caught all 21.

**Review round 5 (re-review of 7dbe3cd: FIX FIRST).**

- MUST FIX: the exemption covered the whole of `GitHubRest.ps1`. A new
  helper in that file, with a name outside the merge pattern, passed with
  no finding while it sent a PUT to the merge path through
  `Invoke-SfGitHubCall`, called `& gh pr merge`, or called `gh api -X PUT`.
  Hard rule 2 sends every new GitHub call to that file, so this was an easy
  mistake to make. Now only `Invoke-SfGitHubRest` and `Invoke-SfGitHubCall`,
  by name, are exempt; every other function of the file, and its top-level
  code, is read by every rule. The three forms are planted cases, and a
  test proves the two real boundary functions still pass.
- The header said the boundary file "refuses PUT itself". Only
  `Invoke-SfGitHubRest` refuses PUT; `Invoke-SfGitHubCall` sends what it is
  given (`GitHubRest.ps1`). The header now says so.
- Closed with a one-line rule each, which no real code trips: a switch
  clause that is not a constant or a literal script block, `$Host`, a cast
  to a delegate or a script block, and a string that names the `function:`
  or `alias:` drive (so `Remove-Item` on `function:` is a finding). Each has
  a planted case.
- Added to SF-GATE-LIMITS-1 as known limits: an index whose value is not a
  constant (real code indexes with variables everywhere), `PSObject.Properties`
  (real code reads `$Read.PSObject.Properties['Title']`), a write through
  `-ErrorVariable`, a hashtable cast to a .NET type, and `WriteAllText` with
  a path from a variable.

Mutation checks of this round: 5 applied, 5 caught (each restored in a
`finally`; `git status` clean after). C01 the exemption widened back to the
whole file; C02 the switch clause rule; C03 `$Host`; C04 the delegate and
script block cast rule; C05 the drive string rule.
