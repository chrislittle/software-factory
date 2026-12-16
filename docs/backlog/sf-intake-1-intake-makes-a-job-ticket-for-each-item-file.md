# SF-INTAKE-1: intake makes a job ticket for each new item file

**DONE 2026-12-16.** PR: feat/sf-intake-1-item-to-job-ticket. Filed 2026-11-29 by SF-README-2. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-INTAKE-1** | 2026-12-16. **The coordinator makes one job ticket at To sort for each OPEN item file, in the run with no issue** |

## What is wrong

`docs/design.md` "How a job moves", step 2: intake makes a job ticket (a
GitHub issue) for each backlog item, and the decider sorts it. Found while
SF-README-2 wrote the README section "Use the factory": no code on `main`
makes a job ticket from an item file. The coordinator steps only the job
tickets that already exist (`Get-SfNextStep`, from the state `ready` on).
So today the owner opens each job ticket by hand, with its labels.

SF-DECIDER-1 is the decider's answer at intake (eligible, size, version
kind). SF-BOOTSTRAP-IMPORT-1 writes item files for an existing backlog.
Neither makes the issue for a new item file.

README.md names this work as "Coming" and links this file. Change that line
when this item closes.

## What it must prove

- A Pester test: for each item file in the target's `docs/backlog` with no
  job ticket, the step makes exactly one issue, with the item path and the
  state `to-sort`; a second run makes no second issue (CLAUDE.md hard
  rule 3, with a kill-resume test).
- An item file that a job ticket already names, and a DONE item, get no
  issue.
- A failed read of the issues is Not known, and the step makes no issue
  (CLAUDE.md hard rule 13).
- A mutation check on each rule, and one sandbox run in `factory-sandbox`.

## Added 2026-12-03 (SF-LOOPS-DESIGN-1)

SF-DONE-MEANS-1 adds one write to intake: the sentences that say what
"done" means for the job (design section 3b). SF-OUTER-LOOP-1 sends each
backlog item that feedback made through this same intake step.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

Design section 4b: at intake, the decider also proposes the priority of
the job (SF-PRIORITY-DECIDER-1). This item makes the job ticket with no
priority label. It never writes `priority:normal` as a default: no priority
is a default.

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).
