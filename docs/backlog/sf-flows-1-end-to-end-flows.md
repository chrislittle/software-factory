# SF-FLOWS-1: every flow of the factory runs end to end in the sandbox

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: sandbox run.

> **Open board** | Stage 2: flows | 10 | **SF-FLOWS-1** | **No job has yet gone from intake to merged with every gate** |

## What it is

Design section 10, stage 2. After the pieces of stage 1 pass, the flows run end
to end in `factory-sandbox`. Features, priority, versions and the release have
their own items (SF-FEATURES-1, SF-PRIORITY-1, SF-VERSIONS-1,
SF-RELEASE-FLOW-1).

## What it must prove

Each flow, run in the sandbox, with its result written here:

- intake to merged, with every gate;
- sent back by review, then merged;
- CI fails, the job goes back to the builder with the failing test;
- 3 rounds, then the job waits for the owner;
- main goes red after a merge: merging stops, the failure is filed as the
  first job, and the owner is told; the fix is a revert pull request, never a
  rewrite of main;
- the owner pauses the factory: no merge and no new worker until he resumes;
- two events at once for one job: one step, not two;
- a day with the PC off: cloud jobs still start, finish and merge, and PC-only
  jobs wait and say why;
- the app closed and opened again mid-batch: every job carried on.

Found again by SF-SECURITY-REVIEW-1 (SR-06), 2026-11-29: no job has gone from item file to merge, and the review says most of the remaining risk is at the joints. The freeze it asks for is SF-SCOPE-FREEZE-1 (`docs/reviews/2026-11-30-security-and-engineering-review.md`).

## Added 2026-12-03 (SF-LOOPS-DESIGN-1)

The owner decided on 2026-12-03 that three items come before this run
(design section 14.10): SF-DONE-MEANS-1, SF-FAIL-BEFORE-PASS-AFTER-1 and
SF-GAMING-REVIEW-1. The flow "intake to merged, with every gate" then has
these gates too. The flow "main goes red after a merge" is the first
feedback source of the outer loop (design section 3b; SF-OUTER-LOOP-1).

## Note from SF-ARCH-REVIEW-1 (2026-12-16)

Finding 1 (blocks v1): no job has gone from a job ticket to a merge on any host, and the scope freeze did not hold (design section 14.10). On 2026-12-16 the owner restated the freeze: no new part starts until this item records one end-to-end run.

The ranked list of the items that block the first run (finding 2), first to last:

1. SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1: the install writes the start scripts that the registry names.
2. SF-WORKTYPE-SCRIPTS-GATE-1: the coordinator writes no start record for a work type with no start script.
3. SF-INTAKE-1: intake makes a job ticket for each item file.
4. SF-DECIDER-WORKFLOW-1: a decider answer that counts, posted with the decider GitHub App.
5. SF-REVIEWER-SOURCE-MATCH-1: the reviewer runs where the install trusts it. Done 2026-12-28: it does in a new install, and the report says so where it does not.
6. SF-CLOUD-REVIEWERS-1: a reviewer that runs off the PC.
7. SF-ACTIONS-HOST-PR-1: a job of the GitHub Actions coordinator gets its pull request. Done 2026-12-28. Since 2026-12-31 the session of the last reviewer opens it (SF-CI-AFTER-REVIEW-1).
8. SF-COPILOT-AGENT-START-ACTIONS-COORDINATOR-1: for a Copilot owner, the start label of the GitHub Actions coordinator starts the Copilot cloud agent.

Items 7 and 8 apply only when the GitHub Actions coordinator runs the first job. SF-FIRST-RUN-LIST-1 keeps the full list.

Finding 2 (blocks v1): a new install cannot move a job. The install writes no start script (`BootstrapPlan.ps1:1340-1347`); intake and the decider are not built; the install trusts the reviewer only through the GitHub App `claude` (`BootstrapPlan.ps1:358`), but the catalogue runs the reviewer on the PC (`work-types.catalog.json:163`) and the PC command refuses to start it (`PcWorkerStart.ps1:331-335`); no cloud reviewer exists; for a Copilot owner the coordinator's label starts no workflow (design lines 275-279), and the workflow cannot open the pull request (`factory-coordinator.yml:37`, `pull-requests: read`).

## Note from SF-WORKTYPE-STARTER-SET-1 (2026-12-16)

A new install now sets on only the starter set (design section 7, The
starter set). The first end-to-end run of this item uses only that set.
That run is the proof of the set, and SF-WORKTYPE-STARTER-SET-1 does not
claim it.
