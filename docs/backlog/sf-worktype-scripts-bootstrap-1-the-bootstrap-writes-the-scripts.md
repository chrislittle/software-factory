# SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: the bootstrap writes the scripts of the work types that are on

**DONE 2026-12-16.** PR: feat/sf-worktype-scripts-bootstrap-1-install-writes-scripts. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1** | 2026-12-16. **The bootstrap writes the start, status and stop scripts of each work type that is on and has templates in the factory** |

## What it is

Design section 13, step 5. The bootstrap pull request holds the registry,
and the registry names a start, a status and a stop script for each work
type. The bootstrap writes none: no script template exists. Since
SF-WORKTYPE-SCRIPTS-1 it says so in Your actions, and the readiness line
"Work-type scripts" is Missing after a new install.

The templates come from the items of each place: SF-WORKER-START-PC-1,
SF-WORKER-START-CLOUD-1, SF-WORKER-START-GITHUB-1 and
SF-REVIEWER-RULES-CHECKOUT-1. This item is the common part, as `agentFile`
is for the agent definitions.

## What it must prove

- The catalogue names the script templates of each entry, so a new entry
  needs no code.
- The bootstrap pull request holds the three scripts of each work type that
  is on and gets a start record. A test reads the plan's files.
- A script the target already has is never changed; when its text is not
  the template's, Your actions says so.
- After the pull request, `Get-SfWorkTypeScriptProblem` finds no problem
  for the plan's own registry, and the Your actions line is gone.
- A template holds no call that leaves the process outside the module's
  boundary folder (CLAUDE.md hard rule 2), and `Boundary.Tests.ps1` reads
  the templates.
- A second run changes nothing.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

## Done (2026-12-16)

What was built:

- The catalogue names the template of each script. The script path
  `.factory/work-types/<key>/<name>.ps1` of a catalogue entry has its
  template at `Templates/bootstrap/work-types/<key>/<name>.ps1`
  (`Get-SfWorkTypeScriptTemplateName`). A new catalogue entry needs its
  entry and its template files, and no code. This keeps the registry
  schema at version 3: a new field such as `scriptTemplates` would need a
  schema change for a fact the path already holds.
- `Get-SfWorkTypeScriptPlan` (new file
  `Private/bootstrap/WorkTypeScriptPlan.ps1`): the scripts of each entry
  that is on and fills a role with a start record (the entries that
  `Get-SfWorkTypeScriptProblem` reads), only for an entry the catalogue
  has, only at the catalogue's path, only when the factory has the
  template (`Test-SfBootstrapTemplate`). A script the target has is never
  changed; another text gets one Your actions line.
- `Get-SfCopilotAgentScriptPlan` now calls the same function, for the
  Copilot cloud agent only. `New-SfBootstrapPlan` calls it for every other
  work type, so the Copilot scripts keep the gate of the Copilot start.
- The Your actions line of the scripts now starts "The target and the
  bootstrap pull request do not hold these scripts." and names only the
  scripts that no bootstrap pull request holds. An own open bootstrap pull
  request holds exactly the planned files, so its scripts count. A branch
  in the way holds none.
- Today a new `-Tools claude` install writes the scripts of the Claude Code
  builder on the PC and the Claude cloud builder. The reviewers have no
  template yet (SF-CLOUD-REVIEWERS-1, SF-REVIEWER-RULES-CHECKOUT-1), so
  the line names only them. With their templates, the line is gone: a
  test plants them and shows it.
- `tests/unit/Boundary.Tests.ps1` proves that its repository scan reads
  every template under `Templates/bootstrap/work-types`, and that it finds
  a call planted in a template.

Tests: `tests/unit/WorkTypeScriptBootstrap.Tests.ps1` (24 tests, 31 cases
under Pester 5.9.1): the template rule for each catalogue path and 8 paths
outside the folder; no orphan template; the scripts of the two Claude
builders with the template text; none for a work type that is off, that
gets no start record, or that has no template; a reviewer once its
template is there; a new catalogue entry with no code; the risky paths; a
script the target has, with the template text or another; a changed
registry path, also one that names another template; an entry the
catalogue does not have; no problem after the pull request with all
templates; the line names only the reviewers otherwise; an own open pull
request; a second run; a run killed after the branch and after the pull
request; a pull request that lacks a script; the Copilot gate. Changed to
the new rule, each with a comment: `Bootstrap.Tests.ps1` (the file list),
`WorkerScripts.Tests.ps1` (the line and the readiness line),
`CopilotStartBootstrap.Tests.ps1` (the line, and a new test that each file
is in the pull request once). `Boundary.Tests.ps1`: 2 new tests.

Kill-resume: the plan is pure, and the writes are the existing pull
request step. The tests stop a run after the branch push (the next run
writes nothing, and after the branch is gone plans the same scripts) and
after the pull request (the next run vouches for it and opens no second
one).

Mutation checks under Pester 5.9.1: 19 applied, 19 caught. Each ran
against its test file, and the file was restored; `git status` was clean.

- M1 the template rule takes any path under `.factory/`: 6 failed.
- M2 no check that the template exists: 17.
- M3 an entry that is off gets scripts: 2.
- M4 a role with no start record gets scripts: 1.
- M5 no catalogue path rule: survived at first. The only changed path in
  the tests had no template. The new test with a path of another template
  caught it: 1.
- M6 no check that the catalogue has the entry: 1 (the plan throws).
- M7 a script the target has is written over: 3.
- M8 no line for another text: 1.
- M9 the entry filter ignored: 1. M10 the plan of the other work types
  takes the Copilot cloud agent: 1. M16 the Copilot plan takes every work
  type: 1 (`CopilotStartBootstrap.Tests.ps1`).
- M11 the scripts not added to the files: 9.
- M12 the lines of another text not added to Your actions: 1.
- M13 an own open pull request does not count: 1. M19 a branch in the way
  counts: 1. M14 the scripts of this plan do not count: 3.
- M15 every template "exists": 18.
- M17 the boundary scan skips the templates: 2 (`Boundary.Tests.ps1`).
- M18 the old first sentence of the line: 1.

Not mutated: the LF line ends of the template text (the templates are LF
in the repository, so the change gives the same text), and the check for a
path planned twice (two catalogue keys cannot share a path under
`.factory/work-types/<key>/`).

Found on the way:

- A bootstrap pull request that a factory before this change opened lacks
  the scripts, so the next run stops and calls it not the bootstrap's.
  That is the same defect as SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1;
  its file now says so.
- An install writes the scripts of a PC builder too, when it is on. The
  PC command reads them from the default branch (design section 7).

Documents: changed docs/design.md (section 7, Where the scripts come from;
section 13, step 5; the update table of section 15), docs/architecture.md
(what the install writes, test counts), docs/user-guide.md (the readiness
line), docs/agent-guide.md (the results after an install), and the item
file of SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1. Checked, no change:
docs/owner-actions.md (action 17 already says the bootstrap writes the
Copilot scripts with the workflow), docs/schema-changes.md and schemas/
(no schema changed), README.md.

No new item: each gap left has its item (the reviewer templates in
SF-CLOUD-REVIEWERS-1 and SF-REVIEWER-RULES-CHECKOUT-1, the earlier pull
request in SF-COPILOT-AGENT-START-BOOTSTRAP-OPEN-PR-1, the update of a
script with an older template text in SF-FACTORY-UPDATE-JOB-1).