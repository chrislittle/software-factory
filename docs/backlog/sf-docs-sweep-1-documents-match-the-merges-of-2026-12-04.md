# SF-DOCS-SWEEP-1: the owner documents and the agent documents match what main holds after the merges of 2026-12-04

**DONE 2026-12-04.** PR: docs/sf-docs-sweep-1. Filed 2026-12-04 by the coordinating session, from a read-only audit after pull requests 75 to 86. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-DOCS-SWEEP-1** | 2026-12-04. **The README, the user guide, the architecture document, the design, the progress log, owner actions and the routines README now say what main holds** |

## What was wrong

Twelve pull requests merged on 2026-12-04 (75 to 86). A read-only audit
found 21 places in the owner documents and the agent documents that still
said an older state. Examples: the README said that the part that starts
the cloud builder is not built. The architecture document named older
schema versions and older test counts. The design said that no part of
section 7 is built.

## What it must prove

- Each defect of the audit is fixed, or skipped with the reason.
- Each changed sentence states only what the code, an item's status line or
  a recorded sandbox run shows.
- The full suite and the node tests pass.

## Done (2026-12-04)

The first commit of the branch recorded the owner's two Claude Security
branch scans in `docs/owner-actions.md`, action 5. Each defect of the audit
was checked against the code or the item's status line first.

**Fixed (21 of 21):**

1. README: the part that starts the cloud builder is built, ran once in a
   sandbox repository, and is not proven end to end.
2. README tools picture: the Claude Code cloud session has the mark "built,
   not proven yet" in `tools-light.svg` and `tools-dark.svg`. The desc text
   of both files and the README alt text changed together.
3. README seam checks: the test record check is "partly built". The guard's
   check is built and off; the part that runs the two test runs is not
   built (SF-TEST-RECORD-WRITER-1). The count sentence says one built, one
   partly built, two not built.
4. User guide: the Settings file line of the readiness check names the
   schema version and says if the test record check and the gaming check
   are on or off (`FactoryReady.ps1`).
5. to 12. Architecture document, now dated 2026-12-04: schema versions
   (merge-proof v4, guard-decision v3, target-settings v4, and the two
   worker script schemas in the table); the test record check and the
   gaming check in the guard's list; testRecord, the testRecord kind and
   gamingCheck in the settings file; the cloud worker start in section 1,
   section 2 and a new section 3.13; `Private/workers/` and the worker
   templates in the folder table; `WorkerScriptRun.ps1` in the boundary
   list; the 30 minute limit of the tests job and the CiResult check of
   it; the ReadmeQuickStart gate on the agent guide; every test count
   recounted from the `It` lines (with DoneMeans, ModelFamily,
   WorkerScripts, CloudWorkerStart and CloudWorkerRoutine added); section 7
   names SF-TEST-RECORD-WRITER-1, the live run of SF-CLOUD-TEST-TOOLS-1,
   SF-WORKER-START-PC-1, SF-WORKER-START-GITHUB-1 and
   SF-WORKTYPE-SCRIPTS-BOOTSTRAP-1.
13. Owner actions: choice C (the merge command) is built
   (SF-MERGE-COMMAND-1, done 2026-11-29).
14. Progress log: a 2026-12-04 entry for pull requests 61 to 86. Next no
   longer asks for the scope freeze decision, and names
   SF-TEST-RECORD-WRITER-1.
15. Design status line: the sections that changed on 2026-12-04. The audit
   named 3a, 3b, 4, 5, 7, 14.9, 15 and 16. `git log` showed that
   SF-QUEUE-AGENT-1 (pull request 76) also changed sections 4b, 6 and 11,
   so the line names them too.
16. Design section 3b: the two parts of the inner loop are partly built,
   and the test that fails before and passes after says what is built and
   what is not.
17. Design section 3b "What is built" and 14.10: the three items before the
   first end-to-end run are done; SF-TEST-RECORD-WRITER-1 is still open.
18. Design section 7: the part for Anthropic's cloud is built and ran once
   in factory-sandbox; the PC part and the GitHub-hosted runner part are
   not built.
19. Design section 7: the sandbox run is recorded (job ticket 46, one
   coordinator run and one cloud worker run, branch `factory/job-46`).
   "Not verified yet" now holds only what is not measured.
20. Design section 15: the bootstrap moves a version 1 settings file to
   version 4 (`ConvertTo-SfSettingsNewestVersion`); the settings reader
   reads versions 2, 3 and 4; the registry reader reads 1 and 2; the status
   comment reader reads 1, 2 and 3.
21. `src/routines/README.md`: the test tools step of the cloud worker task
   is to prove in a live cloud run (SF-CLOUD-TEST-TOOLS-1).

Also: SF-CLOUD-TEST-TOOLS-1 said in two places that the owner pastes the new
prompt into the task. The coordinating session updated the prompt of the
sandbox cloud worker task on 2026-12-04, and the task stays disabled. Both
places now say that.

**Skipped:** none.

**Tests.** Documents only, so no test changed. The touched gates passed
(ReadmeQuickStart, Ledger, CopilotInstructions, NoLiveIdentifiers,
SourceHygiene, and also CloudWorkerRoutine, ProductNames and FactoryWords).
The full suite passed: 3895 Pester tests passed, 0 failed, and 167 node
tests in 8 files passed. No mutation check: no rule changed.

**New item filed:** SF-ARCH-PICTURE-CLOUD-WORKER-1 (the picture of where
each part runs does not show the cloud worker task).

Independent review round 1, FIX FIRST, all fixed in the next commit:

- MUST FIX: the progress log said each item file holds its review rounds.
  Some items do not, and five chore pull requests have no item file. It
  now says each item file holds what was built and how it was checked.
- MUST FIX: architecture section 3.13 said one claim comment. The code
  tries up to 3 times, so it now says up to 3 claim comments.
- NOTES: design 14.10 names where the freeze line for
  SF-TEST-RECORD-WRITER-1 comes from, and that the owner can reverse it;
  the progress log names the two scanned branches; the SF-CLOUD-TEST-TOOLS-1
  item says its sentence is the record of the prompt update.
