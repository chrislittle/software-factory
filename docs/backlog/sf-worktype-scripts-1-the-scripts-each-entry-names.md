# SF-WORKTYPE-SCRIPTS-1: the start, status and stop scripts that each registry entry names exist and are checked

**DONE 2026-11-30.** PR: feat/sf-worktype-scripts-1. Filed 2026-11-28 by SF-REGISTRY-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORKTYPE-SCRIPTS-1** | 2026-11-30. **The design says what starts a worker in each place, the scripts have one contract, and the readiness check names each missing script** |

## What it is

Design section 7: each work type has three scripts (start, status, stop). The
schema `work-types` (SF-REGISTRY-1) requires the three paths in each entry,
and the sample names `.factory/work-types/<key>/start.ps1` and the two
others. No script exists, and nothing checks that a path in the registry
points to a script. The coordinator would then fail when it starts a worker,
not when the registry is written.

Each work-type item builds its own scripts (SF-COPILOT-AGENT-1,
SF-CLOUD-BUILDER-1, SF-COPILOT-CLI-1, and the reviewer and decider items).
This item is the common part: one contract for what each script takes and
returns, and a check that every entry that is on has its three scripts.
The reviewer's start script starts Claude Code in a checkout of the rules
commit of its start record: SF-REVIEWER-RULES-CHECKOUT-1 builds that part.

## What it must prove

- One contract (inputs, output, exit codes) for the start, status and stop
  scripts, with a schema for the output (hard rule 1).
- A test: a registry entry that is on and whose script is missing is refused
  by name, before any job starts.
- The bootstrap (SF-BOOTSTRAP-1) writes the scripts of the work types that
  are on.

## Done (2026-11-30)

**What was wrong first.** The design said that the coordinator writes a
start record, and never said what runs a work type's start script in the
place where the work type runs. A coordinator in the cloud cannot run a
script on the PC. So the scripts had no caller, and their content could not
be decided.

**Why it passes the scope freeze** (design section 14.10). The freeze lets
through the work that the end to end run of SF-FLOWS-1 needs. No job
passes Building while nothing starts a worker, so that run needs the start
scripts, and the scripts needed this design and this contract first. The
item starts no new part.

**The design** (`docs/design.md` section 7, How a worker starts; section 12;
section 13). For each place:

- The owner's PC: a command of the factory module on the PC reads the start
  records with `gh` and runs the scripts. A local scheduled task of Claude
  Code Desktop runs that command (SF-PC-WORKERS-DECISION-1, as corrected by
  SF-PC-CHOICE-1).
- Anthropic's cloud: the work type's own cloud scheduled task (formerly a
  routine) runs the start script as the first step of its fixed prompt.
  The owner decided on 2026-11-30 that the GitHub trigger on issue events
  starts it.
- A GitHub-hosted runner: GitHub runs the worker after one REST call. For
  the Copilot cloud agent (formerly Copilot coding agent), the start script
  makes the call that assigns the job ticket. The command on the PC runs
  it, with `gh` as the owner (SF-COPILOT-AGENT-START-DECISION-1, as
  corrected by SF-PC-CHOICE-1).
- The owner's own session, a coordinator and a decider get no start record.

Each fact about Claude Code, cloud scheduled tasks and GitHub in that
section names its page, read 2026-11-30, or a measurement of an earlier
item, or says "not verified".

**What was built.**

- The contract: `schemas/worker-script-input.schema.json` and
  `schemas/worker-script-result.schema.json` (both version 1, with samples
  and entries in `docs/schema-changes.md`); `New-SfWorkerScriptInput` writes
  the input from the coordinator's start record;
  `ConvertFrom-SfWorkerScriptResult` reads the result and the exit code. Any
  answer but exit code 0 with a document for the same worker is Not known.
  The model and the effort are the seam for SF-MODEL-CHOICE-1.
- The check: `Get-SfWorkTypeScriptProblem` names each script of a builder,
  a reviewer or a security reviewer that is on, when the script is not a
  `.ps1` file under `.factory/` or is not on the default branch.
- `Test-SfFactoryReady` has the line "Work-type scripts": Passed, Missing
  with each work type and path, or Not known. It reads the file list that
  the readiness check already had (`Read-SfBootstrapTarget`).
- The bootstrap says in Your actions, and in its pull request, which work
  types have no script. It writes no script.
- `docs/user-guide.md` and the schemas-and-contracts skill name the new
  line and the two documents.

**What this item does not prove.** Two of its three points are proven only
in part, and each rest is its own item:

- "Refused by name, before any job starts": the readiness check and the
  bootstrap refuse by name. The coordinator does not run the check yet
  (SF-WORKTYPE-SCRIPTS-GATE-1).
- "The bootstrap writes the scripts": it writes none, and says so
  (SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1). No script exists yet: each place has
  its own item.

**Tests.** `tests/unit/WorkerScripts.Tests.ps1`, 102 tests after the fix
round (89 before it): the input from
the factory's own start record writer and reader, for each kind; the
samples; each exit code; each result of each script; a result for another
script, work type, job ticket, kind, round or start commit; the check for
each kind, for an entry that is off, for each role with no start record,
for 11 path forms outside `.factory/` and for a path with other capitals;
the readiness line for each result; the bootstrap line. `FactoryReady.Tests.ps1`
has the new line in its list, and its ready target has the scripts.

**Mutation checks: 39 applied, 39 caught.** Each was one change, with the
text found exactly once, run against `WorkerScripts.Tests.ps1`, and the file
restored.

- The input writer (2): the refusal of a reviewer with no rules commit; the
  check against the schema.
- The result reader (16): no exit code; exit code 2; any other exit code;
  no result text; a document that is not one object; another schema
  version; the check against the schema; each of the six fields that name
  the worker; no start commit against a start commit; an input that is not
  a worker script input; a list with one object.
- The check (8): on; a role with a start record; the path under
  `.factory/`; the missing file; the case of the path; the case of
  `.factory`; a segment `.` or `..`; the `.ps1` ending.
- The readiness line and the bootstrap (8): no registry; no file list; a
  problem is Missing; a registry that did not come through its reader; the
  line when the target read fails; the line in the check; the bootstrap's
  Your actions line; the words when no such work type is on.
- The schemas (5): the reason for `refused`, `failed` and `not-known`; the
  results of each of the three scripts; a builder with no rules commit.

Not mutated, because it changes no answer: `-NoEnumerate` on the read of
the input. The schema check of the same text refuses a list.

**Found on the way.**

- `ConvertFrom-Json -AsHashtable` gives a list with one object as that
  object. The result reader keeps the list a list (`-NoEnumerate`). The
  registry reader and the status comment reader use the same call without
  it, and a list of one version 1 document can pass them
  (SF-JSON-LIST-READ-1).
- A stopped mutation run left one file changed. The commit before the
  mutation checks made `git checkout` enough.
- With the bootstrap's settings, a PC reviewer's verdict would not count:
  it posts with `gh` as the owner and no GitHub App, and the trusted source
  names the Claude GitHub App (in SF-WORKER-START-PC-1).
- Each step that starts a worker writes its label before the start record,
  so a cloud worker task that a label event starts can read the job ticket
  before the record is there (in SF-WORKER-START-CLOUD-1).
- The Copilot cloud agent works on a branch `copilot/...`, not on
  `factory/job-<n>`, and writes no end record (in SF-WORKER-START-GITHUB-1).

**New items.**

- The decisions: SF-PC-WORKERS-DECISION-1, SF-CLOUD-WORKER-START-DECISION-1
  and SF-COPILOT-AGENT-START-DECISION-1 (each decided 2026-11-30; see the
  correction below).
- One for each place: SF-WORKER-START-CLOUD-1, SF-WORKER-START-GITHUB-1
  and SF-WORKER-START-PC-1.
- From the decisions: SF-NO-PC-DEFAULT-1 (withdrawn by SF-PC-CHOICE-1) and
  SF-COPILOT-AGENT-START-PROBE-1 (optional).
- The common rest: SF-WORKTYPE-SCRIPTS-GATE-1,
  SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1, SF-WORKTYPE-SCRIPTS-ROLES-1.
- Found on the way: SF-JSON-LIST-READ-1.
- SF-REVIEWER-RULES-CHECKOUT-1, SF-MODEL-CHOICE-1, SF-COPILOT-AGENT-1,
  SF-CLOUD-BUILDER-1 and SF-COPILOT-CLI-1 each got a section that points to
  the contract and to its place's item.

**The review (2026-11-30): FIX FIRST, 1 to fix and 2 notes. What happened
to each.**

- MUST FIX, fixed: `ConvertFrom-SfWorkerScriptResult` threw for a `job`
  too big for a `[long]`, for example 99999999999999999999999. Both schemas
  had `minimum: 1` and no `maximum`. `job` now has `maximum: 9999999999` in
  `worker-script-input` and `worker-script-result`: the largest issue
  number that the coordinator takes. The version stays 1, because version 1
  was never on `main` and no document of it exists
  (`docs/schema-changes.md` says so in both entries). The reader also says
  Not known, and does not throw, for a number that it cannot cast. The
  other casts in the new readers: `round` is bounded 1 to 3 by both
  schemas and is inside the same catch; the exit code and the schema
  version are cast only after a check that they are an `[int]` or a
  `[long]`; `WorkTypeScripts.ps1` has no cast. The input writer takes the
  job as a `[long]` and its schema check refuses one over the maximum.
- NOTE, fixed: the readiness line said "No worker of such a work type can
  start." when only a status or a stop script was missing. It now ends
  with "A work type with no start script starts no worker." only when a
  start script is among the problems. The bootstrap's line uses the same
  rule.
- NOTE, done: the scope freeze paragraph above.
- The new trap kind is in the review-traps skill: a number that a schema
  bounds below and not above, cast to a fixed-width type.

Tests of the fix round: a job number of 10000000000, 9223372036854775808,
99999999999999999999999 and 1e30 in the result and in the input; the
largest job number, 9999999999; a number that does not cast, for `job` and
`round` on each side, with the schema check taken away; an exit code too
big for a `[long]`; the last sentence of the line for a missing start,
status and stop script.

**Mutation checks of the fix round: 5 applied, 5 caught**, and the 7 checks
of the block that moved into the `try` run again, 7 caught. In all, 44
applied, 44 caught.

- The `maximum` of `job` taken out of the result schema: caught.
- The `maximum` of `job` taken out of the input schema: caught.
- The reader's catch changed to a throw: caught.
- The last sentence said always: caught.
- The last sentence said never: caught.

**The owner's decisions of 2026-11-30**, recorded in `docs/design.md`
design rule 2, section 7 (How a worker starts) and section 12:

- PC work types. This branch recorded that the owner took the PC work
  types out of the defaults. That reading was wrong, and SF-PC-CHOICE-1
  corrected it on 2026-11-30. A work type on the PC is a valid choice, and
  the catalogue stays as it is. SF-NO-PC-DEFAULT-1 is withdrawn. Routing
  needs no new rule: a PC builder is on for a risky path, as before.
  SF-FLOWS-1 needs SF-WORKER-START-PC-1 again. What starts the PC workers is
  the maintainer's decision (SF-PC-WORKERS-DECISION-1).
- A Claude cloud worker starts by the GitHub trigger on issue events.
  SF-CLOUD-WORKER-START-DECISION-1 is DECIDED, and SF-WORKER-START-CLOUD-1
  builds it.
- The Copilot cloud agent. This branch recorded "probe first".
  SF-PC-CHOICE-1 corrected it: the owner's choice A stands, the command on
  the PC with `gh` as the owner (SF-COPILOT-AGENT-START-DECISION-1).
  SF-COPILOT-AGENT-START-PROBE-1 holds the two probes, and is optional.
