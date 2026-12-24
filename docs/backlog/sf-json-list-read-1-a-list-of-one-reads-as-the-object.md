# SF-JSON-LIST-READ-1: a reader takes a JSON list with one object in it as that object

**DONE 2026-12-24.** PR: fix/sf-json-list-read-1-a-list-of-one-is-refused. Filed 2026-11-30 by SF-WORKTYPE-SCRIPTS-1. Kind: code.

> **Open board** | Closed since this list was last checked | 1 | **SF-JSON-LIST-READ-1** | 2026-12-24. **A list with one stored document in it is refused, or is Not known, in each reader of a stored document** |

## What it is

`'[{"a":1}]' | ConvertFrom-Json -AsHashtable` gives the one object, not a
list (PowerShell 7.6, seen in the tests of SF-WORKTYPE-SCRIPTS-1). The
registry reader (`ConvertFrom-SfWorkTypeRegistry`) and the status comment
reader (`ConvertFrom-SfStatusComment`) parse this way. For a document of
the newest version they then check the text itself against the schema, and
the schema refuses a list. For a version 1 document they write the parsed
object again as version 2 and check that text, so a list of one version 1
document can pass. Other readers in `src/SoftwareFactory` are not checked
yet. The result reader of SF-WORKTYPE-SCRIPTS-1 parses with `-NoEnumerate`.

No writer of the factory makes such a list. The registry is the owner's
file, and a status comment counts only from a coordinator source.

## What it must prove

- A test for each reader of a stored document: a list with one valid
  document in it is Not known, for each schema version the reader takes.
- The fix in each reader that fails that test, with a mutation check.

## Done (2026-12-24)

**Why it passes the scope freeze** (design section 14.10). It is a defect: a
reader accepted a text that is not the document.

**What was wrong.** `ConvertFrom-Json` gives the one object of a list with
one object in it, unless it gets `-NoEnumerate` (seen again with PowerShell
7.5.4). Eight reads of a stored document had no `-NoEnumerate`.

**What changed.** Those eight reads now keep the list, and each reader
refuses it in its own way. No schema changed, and `docs/design.md` did not
change: no step, label or refusal of the guard is new. No existing refusal has
new words. A newest-version registry or status comment in a list was refused
before by the schema. Now the reason is that it is not one JSON object.

### Every JSON read in src and tools

"Passed" is a list with one valid document in it, before this item. "Test" is
the test in `tests/unit/JsonListRead.Tests.ps1`.

Readers of a stored document that this item changed:

| Reader | Document | Versions | Passed before |
|---|---|---|---|
| `ConvertFrom-SfWorkTypeRegistry` | work-type registry | 1, 2, 3 | 1 and 2 yes; 3 no (the schema) |
| `ConvertFrom-SfStatusComment` | status comment | 1, 2, 3 | 1 and 2 yes; 3 no (the schema) |
| `ConvertTo-SfSettingsNewestVersion` | settings file, for the moves | 1 to 9 | yes, each version |
| `Merge-SfAppSnapshot` (`tools/Export-SfAppSnapshot.ps1` calls it) | app snapshot file | 1 | yes |
| `Read-SfPcWorkerRecord` | `worker.json` | none | yes |
| `Read-SfPcWorkerExit` | `exit.json` | none | yes |
| `Read-SfPcStartRecordFile` | `start-record.json` | none | yes |
| the wrapper in `PcWorkerProcess.ps1` | `worker-command.json` | none | yes: the tool ran |

The bootstrap plan never gave a list to `ConvertTo-SfSettingsNewestVersion`:
its own read keeps the list. So no target got a moved list.

Readers of a stored document that refused the list already. Each has a test
now:

| Reader | Document | Versions |
|---|---|---|
| `Read-SfTargetSettings` | settings file | 2 to 9 |
| `ConvertFrom-SfMergeProofSettingsFile` | settings file, for the merge proof | 2 to 9 |
| `New-SfBootstrapPlan` | settings file | 1 and 9 tested |
| `Test-SfMergeAllowed` (the guard) | merge proof | the newest |
| `ConvertFrom-SfTestRunResult` | test run result | 1 |
| `Get-SfJobFactsAnswer`, `ConvertFrom-SfJobFactsAnswer` | answer of the decider | 1 |
| `Test-SfPcWorkerScriptInput` | worker script input | 1 |
| `ConvertFrom-SfWorkerScriptResult` | worker script input and result | 1 |
| `ConvertFrom-SfAppActionRequest` | app action | 1 |
| the app, `snapshotSource` in `src/app/external/data.js` | app snapshot | 1 |
| the app, `openServerSession` and `checkActionAnswer` in the same file | app session, app action answer | 1 |

`JSON.parse` never takes the object out of a list. The tests of the app are
in `tests/js/app-data.test.js` and `tests/js/app-server.test.js`.

Reads with no `-NoEnumerate` that run only after a reader above accepted the
same text, so a list does not reach them: the second reads in
`ConvertTo-SfAppDocumentRead` (tested, registry 1 to 3 and settings 2 to 9),
in `ConvertFrom-SfStatusComment`, and the version read in `FactoryReady.ps1`.

`New-SfDeciderAnswerComment` (`DeciderRun.ps1`) came from `main` during this
item. It reads the answer again, with `-NoEnumerate`, only after
`ConvertFrom-SfJobFactsAnswer` accepted it.

Reads that are not of a stored document:

- The factory's own files and texts of the same run: the `work-types` schema,
  the bootstrap catalogue, the guard's decision and the proof in
  `Invoke-SfJobMerge`, the guard's decision in `CoordinatorRun.ps1`.
- `JsonDocument` in `GuardHelpers.ps1` looks only for a field name given two
  times. It does not take the object out of a list.
- Answers of GitHub where a list can be the right shape
  (`Invoke-SfGitHubRest`, `AppSnapshotGitHub.ps1`, `FactoryReadyGitHub.ps1`):
  they have `-NoEnumerate` already, and did not change.
- Output of Claude Code (`ConvertFrom-SfPcWorkerDenials`, `PcToolSignIn.ps1`):
  they have `-NoEnumerate` already, and did not change.
- The job results in the `CI result` job, which GitHub makes in the workflow,
  and the workflow check that the bootstrap writes, which only parses.
- `tools/Invoke-SfPesterParallel.ps1`, the result file of a test group: the
  same run writes the file, reads it one time and removes it.
- `snapshotSource` in the app parses again the text that it made itself, to
  give a copy.
- The start, end, test and lock records are marker lines, not JSON. No reader
  of a pin or a release record exists yet in `src/`.
- The other reads that still take a list of one are in SF-JSON-LIST-READ-2.

**Tests.** `tests/unit/JsonListRead.Tests.ps1`: 57 tests. Each one first
reads the document alone, then the list. 22 of them failed before the fix, for
the list. The wrapper test runs the real wrapper in a local process.

**Mutation checks: 9 applied, 9 caught** for the new rules: `-NoEnumerate`
removed in each of the eight reads, and the check in the wrapper removed. In
the ten reads that were right already, `-NoEnumerate` was removed too: 8
caught. The 2 others (`ConvertFrom-SfJobFactsAnswer`,
`Test-SfPcWorkerScriptInput`) change nothing: the schema check after them
refuses the list, with the same answer.

**New item:** SF-JSON-LIST-READ-2, the reads that are left.

**Review (2026-12-24, commit f6b3b91): 1 to fix, 2 notes.**

- To fix: the list of JSON reads left out the result file of a test group in
  `tools/Invoke-SfPesterParallel.ps1`, because another read of that file was on
  the list. The search ran again, and each hit was matched by its line. The
  list now has that read, and the copy that `snapshotSource` makes, which was
  missing too. The review-traps skill has this kind of defect as a new entry.
- Note: `Read-SfPcWorkerRecord` and `Read-SfPcWorkerExit` refuse a list
  because the read of a field gives null, or throws in strict mode, where other
  readers check for one JSON object. The code stays: with that check added, no test could tell it from
  the code without it (two mutations survived). A comment at each reader says
  how it refuses the list.
- Note: SF-JSON-LIST-READ-2 now gives the answer of the merge call first, as
  the most important gap.

**Security pass (2026-12-24, commit cc23644): clean, 0 to fix, 1 note.** The
comments at those two readers said that the read of a field on a list always
throws. A run with PowerShell 7.5.4 showed that it gives null, and throws only
in strict mode. The answer is not-known both ways. The comments are corrected.
