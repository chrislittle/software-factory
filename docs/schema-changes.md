# Schema changes

One entry for each new schema and each schema change, newest first. The form is
in the schemas-and-contracts skill: a heading `## <schema> v1 new (<date>,
<ITEM-ID>)` or `## <schema> vN -> vM (<date>, <ITEM-ID>)`, then the paragraphs
**Change.**, **Why.** and **Old documents.**

The first schemas are `target-settings` (SF-SETTINGS-1), and `merge-proof`
and `guard-decision` (SF-GUARD-1). Next come SF-STEP-TABLE-1 (`job-status`)
and SF-REGISTRY-1 (`work-types`).

## app-snapshot v3 -> v4 (2026-12-31, SF-MODEL-NEWEST-1)

**Change.** `schemaVersion` is 4. Each event of a job has `model`: the Claude
model that the session of that worker used at its start, or null. It comes from
the line `Model:` of the claim comment, which only a worker in Anthropic's cloud
writes. It is `claude-` and then lower-case letters, digits and dashes, at most
64 characters. `Start-SfApp` and `tools/Export-SfAppSnapshot.ps1` write it. No
other field changed.

**Why.** A cloud worker follows the newest model of its family by itself
(design section 7, The newest Claude model). So the registry does not say which
version did the work, and the control panel must show it (section 11, The model
of each worker).

**Old documents.** The app reads versions 1 to 4. An event of an older snapshot
has no `model`, and the page says Not known. `Merge-SfAppSnapshot` moves an
older file to version 4, with `model` null in each event that it keeps. Another
version is refused by its number. An app from before this change shows Not known
for a version 4 snapshot. Tests: `AppSnapshot.Tests.ps1`,
`AppJobEvents.Tests.ps1`, `SessionModel.Tests.ps1` and
`tests/js/app-data.test.js`.

## app-snapshot v2 -> v3 (2026-12-31, SF-APP-ONE-JOB-1)

**Change.** `schemaVersion` is 3. Each job has `events`: what happened to it,
from the records on the job ticket, oldest first. It is null when GitHub did
not give the comments or when the settings file is not known. Each CI result
run has `completedAt`: when that job ended, or null. Each repository has
`gitHubRequests`: how many GitHub requests the read made. Each job has
`pullRequest`: the pull request of its own branch in the target
(`Select-SfJobPullRequest`), with `result` (one, none or not-known) and
`number`. That pull request is in `pullRequests` also when its text closes no
issue, so `closesIssues` can be empty. `Start-SfApp` and
`tools/Export-SfAppSnapshot.ps1` write them. No other field changed.

**Why.** The owner could not follow one job in one place (design section 11,
One job from its start to its merge). The page also reads again by itself, and
it needs the count of requests to choose the time between two reads. Anybody
can write `Closes #<issue>` in a pull request, so the app cannot take the pull
request of a job from that text.

**Old documents.** The app reads versions 1, 2 and 3. A job of an older
snapshot has no `events` and no `pullRequest`, and the page says Not known for
them.
`Merge-SfAppSnapshot` moves an older file to version 3: `events`,
`completedAt` and `gitHubRequests` are null in each entry that it keeps, and
`pullRequest` is not-known.
Another version is refused by its number. An app from before this change
shows Not known for a version 3 snapshot. Tests: `AppSnapshot.Tests.ps1`,
`AppJobEvents.Tests.ps1` and `tests/js/app-data.test.js`.

## job-status v5 -> v6 (2026-12-31, SF-READY-TO-MERGE-1)

**Change.** `schemaVersion` is 6. One new required field, `ownerMerge`: null,
or the merge command that the owner runs now. It holds `commit` (the commit
that the guard allowed), `pullRequest` and `command`. The command has one
form, and the schema refuses any other text. A document with `ownerMerge` must
have the state `ci` and `needsOwner` false. No other field changed.

**Why.** A job that the guard allowed waits at CI for the owner's merge
command. Only the text of `reason` said so, and the app cannot read a command
from a sentence with safety. The step table writes the field on the allow,
when the owner makes the merge call. Every other status write writes null,
also the merge command. The field counts only while its commit is the head
commit of the job. It is no proof: the merge command runs the guard again.

**Old documents.** The reader reads versions 1 to 5 too. An older document has
no merge command. An older document that holds `ownerMerge` is Not known. The
next status write is version 6, so a job that waits with a version 5 comment
gets one write more. The fixture `tests/fixtures/job-status/version-5.json` is
the sample as it was. The app reads versions 1 to 6. An app from before this
change shows Not known for a version 6 comment.

## job-status v4 -> v5 (2026-12-26, SF-GUARD-STALE-LOOP-1)

**Change.** `schemaVersion` is 5. One new required field, `staleHead`: null,
or the stale head that stays. It holds `jobCommit` and `guardCommit` (the
two commits), `runs` (the runs in a row with them, 1 to 3) and `since` (the
UTC time from which the coordinator counts). The step table writes it. No
other field changed. `failedReadSince` and `readWaitAt` came with version 4,
from SF-READ-WAIT-TIME-1.

**Why.** A job whose pull request gives the guard another head than the
branch wrote nothing in each run. No count went up, and the owner was never
asked (design section 5, A stale head that stays). A run whose reads all work
and that finds no such head writes null.

**Old documents.** The reader reads versions 1 to 4 too. An older document
has no stale head, so its count starts at 1. An older document that holds
`staleHead` is Not known. The next status write is version 5. The fixture
`tests/fixtures/job-status/version-4.json` is the sample as it was. The app
reads versions 1 to 5. An app from before this change shows Not known for a
version 5 comment.

## job-status v3 -> v4 (2026-12-25, SF-READ-WAIT-TIME-1)

**Change.** `schemaVersion` is 4. Two new required fields, each a UTC time
(`2026-12-24T10:00:00Z`) or null. `failedReadSince` is the time from which
the coordinator counts the failed reads of `failedReadRuns`. `readWaitAt` is
the read wait mark: the time at which the failed reads passed the limit. A
document with `readWaitAt` must have `failedReadRuns` 3 and a
`failedReadSince`. The mark says nothing about `needsOwner`: failed reads
never set it. No other field changed.

**Why.** Failed reads counted runs, so a burst of events reached the limit in
minutes. The wait for the owner then never ended, also when GitHub answered
again. The limit is now a time, and the wait has its own mark. The
coordinator sets it and clears it, and the owner does nothing (design section
14.1).

**Old documents.** The reader reads versions 1, 2 and 3 too. An older
document has null for the two times. An older count with no time is counted
from the next failed read, and an older wait for the owner stays, because
nothing proves its cause. An older document that holds one of the two fields
is Not known. The next status write is version 4. The fixture
`tests/fixtures/job-status/version-3.json` is the sample as it was. The app
reads versions 1 to 4. An app from before this change shows Not known for a
version 4 comment.

## merge-proof v8 -> v9 (2026-12-25, SF-CI-CALLED-FILES-1)

**Change.** `schemaVersion` is 9. `ciCalledFiles` is a new necessary field:
what the files of the repository that the CI workflow calls hold at the head
commit. `continueOnError` lists each place in such a file with
`continue-on-error` (`file`, `job`, `step`). `notKnown` lists each call that
the factory could not follow (`why`, `file`, `job`, `step`, `called`). `why`
is one of a fixed list: `usesNotClear`, `thisRepository`, `dotAction`,
`notThere`, `twoFiles`, `notRead`, `notClear`, `cycle`, `limit`, `tooSlow`,
`attributes`, `attributesNotRead` and `link`. For the last three, `called` is
the `.gitattributes` file or the link, and not the action. `attributes`
says that a line of the file can change the action, or that the factory
cannot prove the opposite.
Two empty lists say that nothing is wrong. The field is null when the files
were not read, or when `ciResultJob.found` is not true. The reader is
`Read-SfCalledFile`, and the writer is `New-SfMergeProof`.

**Why.** A step in a reusable workflow or in an action of the repository can
have `continue-on-error`, and a test can fail there while `CI result` passes
(design section 5, Merging). A version 8 proof did not show it. The guard
refuses the merge for each such place, and refuses as Not known for each call
that nobody could follow. A `.gitattributes` file can change the text of an
action in a git archive, and a link can give the text of another path, so the
stored text of such an action does not count as read. That GitHub uses an
archive is not verified (SF-CI-CALLED-FILES-SANDBOX-1).

**Old documents.** The guard refuses a version 8 proof as Not known ("The
guard knows only merge proof version 9."). A merge proof is built fresh for
each guard call and never stored, so no stored document moves. The tests:
`tests/unit/CalledFiles.Tests.ps1`, `tests/unit/Guard.Tests.ps1` (versions 1
to 8 and 10 are Not known), `tests/unit/GuardAttacks.Tests.ps1`,
`tests/unit/MergeProof.Tests.ps1` and `tests/unit/Schemas.Tests.ps1` (the
samples).

## job-facts-answer v2 -> v3 (2026-12-25, SF-DONE-MEANS-INTAKE-1)

**Change.** A new required field, `doneMeans`: the answer `written` or
`not-sure`, the list `sentences`, and its one-line reason. The decider's
prompt asks for it, `New-SfDeciderAnswerComment` writes it, and
`ConvertFrom-SfJobFactsAnswer` reads it. Two answers that differ in the
answer word do not agree. Two answers that differ only in the sentences
agree, and the sentences of the oldest answer count. The schema does not hold
the rules for a sentence: `ConvertTo-SfDoneMeans` holds them.

**Why.** No step asked the decider what "done" means, so each worker got Not
known. The answer is one field of the same document, so one question to the
decider still gives one answer (design section 4, What "done" means).

**Old documents.** A document of version 1 or 2 has no such answer. The
reader refuses it by its number. Then each fact and the intake answer are not
sure, no sentence is stored, and the job waits for the owner. No decider
workflow ran before version 3, so no target has such an answer.

## work-types v3 -> v5 (2026-12-24, SF-WORKER-TIME-LIMIT-1)

**Change.** `schemaVersion` is 5. A new field, `timeLimitMinutes`: the time
limit of one worker run, a whole number from 1 to 10080. An entry with the
role `builder`, `reviewer` or `security-reviewer` must have it. No other
entry can have it. The bootstrap's catalogue, the two samples and the demo
data of the app are version 5, with 1440 minutes in each such entry.
`ConvertFrom-SfWorkTypeRegistry` gives back version 5.

There is no version 4 on main. An open branch of SF-MODEL-CHOICE-1 uses that
number, so this change does not take it. The reader refuses version 4 by
name. That branch takes a later number when it merges.

**Why.** A worker that never ends kept its job waiting with no end and no
reason (design section 14.3). The coordinator, the command on the PC and the
start of a cloud worker now read the limit.

**Old documents.** The reader still reads versions 1, 2 and 3. It gives each
builder, reviewer and security reviewer entry the default of 1440 minutes
(`Get-SfWorkerTimeLimitDefault`), and never reads a missing limit as "no
limit". A worker whose work type is no longer in the registry gets the same
default. A document of version 1, 2 or 3 that holds the field is refused. A
factory from before this change refuses a version 5 registry by name. So
update the factory in each place where it runs before the registry of the
target.

## merge-proof v7 -> v8 (2026-12-24, SF-CI-RESULT-STEP-1)

**Change.** `schemaVersion` is 8. `ciResultJob`, when `found` is true, has one
more necessary field, `differences`: what differs between the `CI result` job
at the head commit, with the workflow around it, and the factory's own job.
Its values are a fixed list: `workflowEnv`, `workflowDefaults`, `workflowKey`,
`jobKey`, `runsOn`, `timeout`, `step` and `laterStep`. An empty list says that
nothing differs. `found` can also be null: the file is there, and its text
does not show one clear `CI result` job. `ciWorkflowsNotRead` is a new
necessary field: each workflow file on main that the factory could not read.
It is null when GitHub did not give the files. `missingNeeds` and `hasAlways` now
come from the tree of the file, and `hasAlways` is true only for exactly
`always()`. The writer is `New-SfMergeProof` (`Get-SfCiResultJobState`).

**Why.** A branch can change the job's script to `exit 0`, and `CI result`
then passes when a job it needs fails (design section 5, Merging). A version 7
proof did not show it. A line inside a value could also fake `needs` and `if`
(SF-CI-RESULT-READ-TREE-1). The guard refuses the merge for each difference,
and refuses as Not known when `found` is null. A file on main that the
factory cannot read can hold the job, so the guard refuses as Not known when
`ciWorkflowsNotRead` has a file, and names it.

**Old documents.** The guard refuses a version 7 proof as Not known ("The
guard knows only merge proof version 8."). A merge proof is built fresh for
each guard call and never stored, so no stored document moves. The tests:
`tests/unit/CiResultJob.Tests.ps1`, `tests/unit/Guard.Tests.ps1` (versions 1
to 7 and 9 are Not known), `tests/unit/GuardAttacks.Tests.ps1`,
`tests/unit/MergeProof.Tests.ps1` and `tests/unit/Schemas.Tests.ps1` (the
samples).

## job-facts-answer v1 -> v2 (2026-12-24, SF-INTAKE-READY-1)

**Change.** A new required field, `intake`: the answer `eligible`,
`not-for-the-factory` or `not-sure`, and its one-line reason. The decider's
prompt asks for it, `New-SfDeciderAnswerComment` writes it, and
`ConvertFrom-SfJobFactsAnswer` reads it. Two answers that differ in it do
not agree.

**Why.** Nothing said that a job is for the factory, so no job left To sort.
The answer is one field of the same document, so one question to the decider
still gives one answer (design section 4, The intake answer).

**Old documents.** A document of version 1 has no intake answer. The reader
refuses it by its number. Then each fact and the intake answer are not sure,
and the job waits for the owner. No decider workflow ran before version 2,
so no target has such an answer.

## merge-proof v6 -> v7 (2026-12-24, SF-OWNER-LABEL-RULE-1)

**Change.** `schemaVersion` is 7. The required field `ownerWait` is new: true,
false or null. It is true while the job waits for the owner: the label
`factory:needs-owner` is on the job ticket, or an account that is not an
owner removed it. It is false when an owner removed the label, or nobody set
it. It is null when nobody can say. The writer is `New-SfMergeProof`
(`Get-SfOwnerWaitState`), from one new read, the issue events of the job
ticket. No other field changed. The two samples are version 7.

**Why.** The guard read the label only. Any account with write access could
remove it, and the job then did not wait for the owner (finding SR-13 of the
independent review). A new required field changes what a proof must hold, so
the version goes up (hard rule 1).

**Old documents.** The guard refuses a version 6 proof as Not known ("The
guard knows only merge proof version 7."). A merge proof is built fresh for
each guard call and never stored, so no stored document moves. The tests:
`tests/unit/Guard.Tests.ps1` (versions 1 to 6 and 8 are Not known),
`tests/unit/GuardAttacks.Tests.ps1`, `tests/unit/MergeProof.Tests.ps1` and
`tests/unit/Schemas.Tests.ps1` (the samples).

## app-snapshot v1 -> v2 (2026-12-24, SF-CONTROL-ISSUE-JOBS-1)

**Change.** `schemaVersion` is 2. Each repository has the new field
`leftOutIssues`: each issue that the settings file names as the control issue
or the lock issue, and that has the label of a job state, with its number,
its link and a reason. It is empty when there is none, and null when the
issues read failed. `ConvertTo-SfAppSnapshotEntry` writes it. The app
(Problems) and `tools/Export-SfAppSnapshot.ps1` show the reason. Two
descriptions are now true. A job ticket is an issue with a `factory:` label
that the settings file does not name as the control issue or the lock issue.
A CI result run is a job of a workflow run, not a check run
(SF-CI-RESULT-READ-1). The sample and the demo data are version 2.

**Why.** The snapshot no longer holds the control issue or the lock issue.
When the settings file names a real job by mistake, that job left the
snapshot and nothing said so. The coordinator skips it too.

**Old documents.** The page reads versions 1 and 2. Version 1 has no
`leftOutIssues`, so the page names none: the tool that wrote it left no issue
out. The export tool reads a version 1 file and writes it as version 2. A
repository it keeps gets an empty `leftOutIssues`, or null when its issues
were not read. A page from before this change refuses version 2 by name, so
publish the page and the snapshot file together. The tests:
`tests/unit/AppSnapshot.Tests.ps1`, `tests/js/app.test.js`,
`tests/js/app-data.test.js` and `tests/js/app-server.test.js`.

## merge-proof v5 -> v6 (2026-12-24, SF-CI-CONTINUE-ON-ERROR-1)

**Change.** `schemaVersion` is 6. `ciResultJob`, when `found` is true, has one
more necessary field, `continueOnError`: the id of each job of the CI
workflow at the head commit, the `CI result` job too, that has
`continue-on-error` on the job or on a step with any value but the plain word
`false`. An empty list says that no job has it. Null says that the factory
could not read it. The writer is `New-SfMergeProof`
(`Get-SfCiResultJobState`, `Read-SfWorkflowYaml`).

**Why.** GitHub lets a step with `continue-on-error: true` fail and the job
still pass (design section 5, Merging). `CI result` then passes on a test that
failed, and a version 5 proof did not show it. The guard refuses the merge
when the list names a job, and refuses as Not known when it is null.

**Old documents.** The guard refuses a version 5 proof as Not known ("The
guard knows only merge proof version 6."). A merge proof is built fresh for
each guard call and never stored, so no stored document moves. The tests:
`tests/unit/Guard.Tests.ps1` (versions 1 to 5 are Not known),
`tests/unit/MergeProof.Tests.ps1`, `tests/unit/CiContinueOnError.Tests.ps1`
and `tests/unit/Schemas.Tests.ps1` (the samples).

## target-settings v9 -> v10 (2026-12-24, SF-RISKY-GLOB-1)

**Change.** `schemaVersion` is 10. The pattern of `$defs.globs` refuses a
path pattern that holds `!`, `{`, `}` or a comma. The rule is for the four
lists of path patterns: `risk.securityPassPaths`, `risk.layer2ScanPaths`,
`testRecord.notNeededPaths` and `testRecord.testPaths`. No field, type or
default changed. The field table of the reader (`Get-SfTargetSettingsField`)
has the same rule. The reader names each such pattern, and says once for the
list how to write it: one path pattern for each path, and `?` in the place of
the character when a real path holds it. A pattern for a folder must then end
with `/**`: `infra,old` covered every path under it, `infra?old` does not, and
`infra?old/**` does. The bootstrap writes version 10. The
three samples and the demo data of the app are version 10.
`Read-SfTargetSettings` gives back version 10.

**Why.** The factory reads each of these characters as plain text
(`ConvertFrom-SfPathGlob`). So `!infra/**` and `src/{a,b}/k.ps1` matched no
path that the owner meant, the paths got no security pass, and nothing told
the owner. The owner decided on 2026-12-24 to refuse them, not to support
lists in braces (design section 7, When a Paths entry is risky). A document
that version 9 took is now refused, so the version goes up (hard rule 1).

**Old documents.** The reader still reads versions 2 to 9. A version 9 file
with no such pattern is a version 10 file. A file of version 2 to 9 with such
a pattern is refused too, with the same sentences: the
factory reads the character as plain text there too. A plain pattern such as
`infra,old` did protect a real folder of that name, so the owner writes it
again as `infra?old/**`. Until the owner writes the pattern again, the settings
are Not known: the guard refuses each merge, and the app shows the reason.
Versions 9 and 10 have the defaults of version 8
(`Get-SfComplexPlaceDefault`; the app's `complexPlaceDefault`). The
bootstrap's move of a version 9 file to version 10
(`ConvertTo-SfSettingsVersion10`) changes the version number only. It never
rewrites a pattern, because it cannot know which paths the owner meant. The
tests: `tests/unit/SettingsVersion10.Tests.ps1` (each character in each list,
through the reader and the schema; the versions 2 to 9; the move; the floor;
the samples), `tests/unit/Guard.Tests.ps1`, and the tests of the version
number.

## decider-input v1 new (2026-12-16, SF-DECIDER-PROMPT-1)

**Change.** A new schema, `decider-input`: the data that the decider's
model reads for one job ticket. It holds the job ticket's number, its item
ID, its title and text, the item file's path and text, and the two
definitions of the setting `complexity`. `New-SfDeciderInput` writes it,
and the decider workflow puts it in the file `decider-input.json` for the
model (design section 6, What the model reads and writes).

**Why.** The model and the factory's code are two parts. The model reads
one data file and writes one data file, so no comment, label or command is
needed in its reach. The data crosses from the factory's code to the
model, so it gets a schema (hard rule 1).

**Old documents.** None: no document of this schema existed before. The
sample `schemas/samples/decider-input.json` is for another job than the
prompt's example. `tests/unit/DeciderPrompt.Tests.ps1` checks that, the
writer's output against the schema, and that the prompt names each field.

## target-settings v8 -> v9 (2026-12-15, SF-MERGE-WORKFLOW-1)

**Change.** `schemaVersion` is 9. The field `mergeCall` has one more value,
`merge-workflow`: the merge workflow of the target makes the merge call,
with the token of the merge GitHub App (design section 5, The merge
identity). `mergeCall` `merge-workflow` needs `factoryMergesByItself` true:
the schema has a rule for it (an `if`/`then` in `allOf`), and the reader
refuses the file by name. That rule came from the security pass of the same
branch; version 9 was not released yet, so it is part of version 9. No
other field, type, pattern or default changed. The bootstrap
writes version 9 with no `mergeCall`, so a new target stays at
`not-decided`. The three samples are version 9. `Read-SfTargetSettings`
gives back version 9.

**Why.** After the merge identity ruleset is on, only the merge GitHub App
can merge. The merge workflow is the one job that holds its token. The
owner chooses it for each target in the settings file, so the file needs a
value that names it. A new value changes what a file can say, so the
version goes up (hard rule 1). The merge workflow merges with no press of
the owner. With `factoryMergesByItself` false, the guard takes a SHIP from
an account the builders share, because the owner's press is the check
(design section 5, One identity for each role). So a builder could post
SHIP for its own commit and the merge workflow would merge it. The rule
closes that: "The value merge-workflow of who makes the merge call
(mergeCall) needs factoryMergesByItself true. The merge workflow merges
with no press of the owner." The merge job and the coordinator check it
again.

**Old documents.** The reader still reads versions 2 to 8. A file of
version 2 to 8 is a version 9 file with no `mergeCall` of `merge-workflow`.
A file of version 2 to 8 with `mergeCall` `merge-workflow` is refused by
name: "The settings file has schema version N, and it has the mergeCall
value merge-workflow of version 9. Set schemaVersion to 9." A version 9 file
has the defaults of version 8 (`Get-SfComplexPlaceDefault`; the app's
`complexPlaceDefault`). The bootstrap's move of a version 8 file to version 9
(`ConvertTo-SfSettingsVersion9`) changes the version number only. The app
shows "The merge workflow, with the merge GitHub App" for the new value.

## target-settings v7 -> v8 (2026-12-15, SF-ROUTE-BUILDER-HOST-1)

**Change.** `schemaVersion` is 8. The default of
`complexity.complex.runsOn` is now `["pc", "anthropic-cloud"]`, not
`["pc"]`. No field, type or pattern changed. The description of
`complexity` says that the places never open a place for a risky job. The
bootstrap writes version 8 with no `complexity`, so a new target takes the
new default. The three samples are version 8, and the sample
`target-settings.json` writes the new places. `Read-SfTargetSettings` gives
back version 8.

**Why.** The owner decided on 2026-12-15 that a builder in Anthropic's cloud
takes complex jobs and risky jobs (design section 12; choice A of
SF-ROUTE-BUILDER-HOST-1). Probe 6 of SF-ACTION-BUILDER-SANDBOX-1 showed that
such a builder cannot change a rule or read a secret. Since 2026-12-14 no PC
builder is on by default, so with the old default a complex job got no
builder. A changed default changes what a file means, so the version goes
up (hard rule 1).

**Old documents.** The reader still reads versions 2 to 7. A file of
version 2 to 7 that does not give `complexity.complex.runsOn` keeps its old
meaning: a complex job runs on the PC only (`Get-SfComplexPlaceDefault`).
The app shows the default of the file's version (`complexPlaceDefault`),
and Not known for a version it does not know. A file that gives the places
keeps them. The bootstrap's move of a version 7 file to version 8
(`ConvertTo-SfSettingsVersion8`) writes `["pc"]` as the complex places when
the file does not give them, so the moved file means the same. The owner
removes the value to take the new default. The demo data of the app moved
to version 8. The tests: `tests/unit/SettingsVersion8.Tests.ps1` (the
default of each version, version 9 refused, the move),
`tests/js/app-job-facts.test.js` (the page's default of each version), both
held to `tests/fixtures/complex-places-by-version.json`;
`tests/unit/Settings.Tests.ps1` (the reader's default equal to the
schema's), `tests/unit/Registry.Tests.ps1` and `tests/unit/Route.Tests.ps1`
(routing of a complex job).

## target-settings v6 -> v7 (2026-12-14, SF-DECIDER-1)

**Change.** `schemaVersion` is 7. A trusted source can have the kind
`decider`: the account whose comment is the decider's answer about the job
facts (design section 6, How the coordinator reads the decider's answer).
The descriptions of `schemaVersion` and `trustedSources` say so. The owner
writes the source. The bootstrap writes none: no account that it knows is
the decider's own (SF-DECIDER-SOURCE-1). The sample names one decider
GitHub App. `Read-SfTargetSettings` gives back version 7.

**Why.** The coordinator reads the decider's answer from a comment, and a
comment counts only from a trusted source of its kind (design section 5).
A security pass found that the reader must never take an answer from a
stranger, a worker or the job's own builder. So the decider needs a kind
of its own, and a decider source whose login another role uses counts for
nothing.

**Old documents.** The reader still reads versions 2 to 6: a version 6
file is a version 7 file with no decider source. A file of version 2 to 6
with a decider source is refused by name: "Set schemaVersion to 7." The
bootstrap's move runs a version 6 file to version 7 and changes the version
number only (`ConvertTo-SfSettingsVersion7`). The demo data of the app
moved to version 7. The tests: `tests/unit/DeciderAnswer.Tests.ps1` (the
kind, the refusal by name, the move, version 8 refused),
`tests/unit/Settings.Tests.ps1` and `tests/unit/Schemas.Tests.ps1` (the
samples).

## job-facts-answer v1 new (2026-12-14, SF-ROUTE-INPUTS-1)

**Change.** A new schema, `schemas/job-facts-answer.schema.json`, with a
sample. The decider writes one document for one job ticket: its number, its
item ID, and an answer with a one-line reason for each job fact. The scope
is one-job, feature or not-sure. The complexity is simple, complex or
not-sure. The risk is normal, risky or not-sure. The coordinator reads it
(`ConvertFrom-SfJobFactsAnswer`) and writes the job fact labels
(`Get-SfJobFactsWrite`; design section 4, The intake step).

**Why.** The coordinator is the one writer of the job fact labels, and the
decider writes only its answers (design sections 4 and 6). The answers cross
from the decider to the coordinator, so they need a schema (hard rule 1).
The decider is not built (SF-DECIDER-1): this schema is the shape that it
must write.

**Old documents.** None: this is version 1. The reader refuses any other
version by its number, and each fact is then not sure, so the job waits for
the owner. The tests: `tests/unit/JobFacts.Tests.ps1` and
`tests/unit/Schemas.Tests.ps1` (the sample).

## merge-proof v4 -> v5 (2026-12-11, SF-CI-RESULT-READ-1)

**Change.** `schemaVersion` is 5. Each item of `ciResult.runs` and
`mainCiResult.runs` is now a job named `CI result` of a workflow run of the
commit, with `commit`, `status`, `conclusion` and `workflowPath` (the `path`
of its workflow run). The `app` field is gone. The descriptions of
`ciResult`, `mainCiResult`, `runs` and `workflowRuns` say so. The writer is
`New-SfMergeProof` (`ConvertTo-SfMergeProofCiRun`), and its reads are
`actions/runs?head_sha=` and `actions/runs/<id>/jobs` (design section 5, How
the factory reads CI result).

**Why.** GitHub refuses `commits/{sha}/check-runs` to the PC's fine-grained
personal access token (measured 2026-12-11, SF-WORKER-ADMIN-TOKEN-1), so no
proof could show a `CI result` run from the PC. The jobs of a workflow run
need Actions, read, which that token has. Only GitHub Actions makes a
workflow job, so the GitHub App of a run is no longer a fact to write.

**Old documents.** The guard refuses a version 4 proof as Not known ("The
guard knows only merge proof version 5."). A merge proof is built fresh for
each guard call and never stored, so no stored document moves. The tests:
`tests/unit/Guard.Tests.ps1` (versions 1 to 4 and 6 are Not known),
`tests/unit/MergeProof.Tests.ps1` and `tests/unit/Schemas.Tests.ps1` (the
samples).

## test-run-result v1 new (2026-12-05, SF-TEST-RECORD-WRITER-1)

**Change.** A new schema, `schemas/test-run-result.schema.json`, with a
sample. The run job of the test record workflow writes one document, and
the post job reads it (design section 5, The test record, What writes it).
It names the job ticket, the head commit, the merge base and the commit of
main whose settings gave the test command. `result` is `ran`, with each
new or changed test file and its result on the merge base and on the head
commit (`pass` or `fail`), or `not-known`, with a reason that starts with
"Not known:" and no tests.

**Why.** The two jobs of the workflow run apart: the run job runs the job
branch's code with no secret, and the post job posts the record with the
test record GitHub App's token and runs no code of the job branch. The
document is the one thing that crosses between them, so it has a schema
(hard rule 1). The post job checks the job ticket, the head commit and the
merge base against its own inputs, and posts nothing for a document that
does not match or a `not-known` result.

**Old documents.** None: the schema is new.

## target-settings v5 -> v6 (2026-12-05, SF-TEST-RECORD-WRITER-1)

**Change.** The `testRecord` section has two new optional fields.
`testCommand` is the command that runs one test file: a list of at least
two texts, with no control character, that holds the item `{testFile}`
exactly once and not as its first item. The first item is the program.
`testPaths` is the list of glob patterns that name a test file. The
bootstrap writes version 6 for a new settings file, still with no
`testRecord` section. The move from version 5 to version 6
(`ConvertTo-SfSettingsVersion6`) changes the version number only, and the
bootstrap runs the moves in order for an older file.

**Why.** The test record workflow runs the new or changed tests on the
merge base and on the head commit. It takes the command and the patterns
from main's settings file only, never from the job branch (design section
5, The test record, What writes it). A command as a list runs with no
shell, so a file name never becomes part of a command line.

**Old documents.** The reader still reads versions 2 to 5: such a file is
a version 6 file whose `testRecord` section, if any, has no test command
and no test patterns. The test record workflow then posts no record, and
says Not known. A version 2 to 5 file that has `testRecord.testCommand` or
`testRecord.testPaths` is refused by name (`tests/unit/TestRecordWriter.Tests.ps1`).

## target-settings v4 -> v5 (2026-12-05, SF-JOB-FACTS-1)

**Change.** One new optional field, `complexity`: the job fact complexity
of design section 4 (The job facts). It has an entry for each answer,
`simple` and `complex`. Each entry holds `definition`, the text that the
decider reads and the app shows, and `runsOn`, the places where a builder
of that complexity may run (`pc`, `github-hosted-runner` or
`anthropic-cloud`, the words of the registry's `runsOn`). Each value has a
default: a simple job may run anywhere, and a complex job only on the PC.
The bootstrap writes version 5 for a new settings file, with no
`complexity`. The move from version 4 to version 5
(`ConvertTo-SfSettingsVersion5`) changes the version number only, and the
bootstrap runs the moves in order for an older file.

**Why.** Three job facts (scope, risk and complexity) replace the size
label. Routing reads where a builder of each complexity may run from this
one setting (design section 7, How the coordinator routes a job). The
owner can read and change each definition.

**Old documents.** The reader still reads versions 2, 3 and 4: such a file
is a version 5 file with the defaults of `complexity`. A version 2, 3 or 4
file that has `complexity` is refused by name, as for the earlier fields
(`tests/unit/Settings.Tests.ps1`).

## work-types v2 -> v3 (2026-12-05, SF-JOB-FACTS-1)

**Change.** `canDo` lost the values `size-S`, `size-M` and `size-L`. It
now holds only `pc-tools`, `local-suite` and `risky-path`, and an empty
list takes a job that needs none of them. A builder entry still needs the
field `canDo`, but the list can be empty. The samples and the catalogue
are version 3.

**Why.** The size label is gone (design section 4, The job facts). The
setting `complexity` of the settings file now says where a job of each
complexity may go. A size in the registry would be a second rule for the
same choice.

**Old documents.** The reader still reads versions 1 and 2. It takes each
size out of each `canDo` list, and reads the result as version 3
(`tests/unit/Registry.Tests.ps1`). That move is done at each read: the
target's file keeps its old text until the owner changes it.
SF-SCHEMA-MOVES-1 holds the move that writes the new version into the
file. The app leaves a size out of what it shows in the same way.
## merge-proof v3 -> v4 (2026-12-04, SF-GAMING-REVIEW-1)

**Change.** One new required field, `gaming`: the gaming answer of design
section 5 (The gaming answer). It is null when the writer could not read
it, `{ "found": false }` when the job ticket has no review record, or the
answer with its `commit` and its `source`. `answer` is the text after
`Gaming:` on the one `Gaming:` line of the review record, or null when the
record has no such line. `New-SfMergeProof` writes it from the same review
record as `review`, through `Get-SfJobRecord`.

**Why.** No person reads code at the seam (design section 3b). A fix can
make the checks pass and not solve the problem. The reviewer now answers
that question, and the guard needs the answer as proof for the exact
commit.

**Old documents.** The guard knows only version 4. It refuses a version 3
proof as Not known, by name, and checks nothing else
(`tests/unit/Guard.Tests.ps1`). No proof is stored: the coordinator writes
each one fresh from GitHub, so no old document needs a change.

## guard-decision v2 -> v3 (2026-12-04, SF-GAMING-REVIEW-1)

**Change.** One new value of `check` in a reason: `gaming`. The guard
writes it when main's settings file has `gamingCheck` true and the gaming
answer does not pass or is Not known. No field changed.

**Why.** A reader that holds the list of checks (the table of refusals that
clear by themselves, `Get-SfGuardRefusalRows`) must know the new check.

**Old documents.** The step table reads only version 3
(`Test-SfGuardDecisionShape`): a version 2 answer is Not known, and no merge
call is made (`tests/unit/StepTable.Tests.ps1`). No decision is stored: the
guard runs again at each merge call.

## target-settings v3 -> v4 (2026-12-04, SF-GAMING-REVIEW-1)

**Change.** One new optional field, `gamingCheck`, a boolean with the
default false. True switches the gaming check on: the guard asks for the
gaming answer of the review. The bootstrap writes version 4 for a new
settings file, with no `gamingCheck`. The move from version 3 to version 4
(`ConvertTo-SfSettingsVersion4`) changes the version number only, and the
bootstrap runs the moves in order for a version 1 file.

**Why.** No merge may stop on a target whose reviewers do not write the
gaming answer yet. So the check is off until the owner switches it on, as
the test record check is.

**Old documents.** The reader still reads versions 2 and 3: such a file is
a version 4 file with `gamingCheck` false. A version 2 or 3 file that has
`gamingCheck` is refused by name, with the words "Set schemaVersion to 4"
(`tests/unit/Settings.Tests.ps1`). The moves are tested in
`tests/unit/InstallNovice.Tests.ps1`.

## merge-proof v2 -> v3 (2026-12-04, SF-FAIL-BEFORE-PASS-AFTER-1)

**Change.** One new required field, `testRecord`: the test record of design
section 5 (The test record). It is null when the writer could not read it,
`{ "found": false }` when the job ticket has none, or the record with its
`verdict`, its `commit`, its `baseCommit` and its `source`. The kind of a
`source` can now be `testRecord`. `New-SfMergeProof` writes it from the
record comments of the job ticket, through `Get-SfJobRecord`. The record
line of a test record names the base commit:
`<!-- software-factory:record kind=testRecord commit=<commit id> base=<commit id> -->`.

**Why.** The guard read that `CI result` passed on the head commit. It did
not read whether a new test can fail. A test that passes on the old code
proves nothing about the change, and no person reads the test at the seam
(design section 3b).

**Old documents.** The guard knows only version 3. It refuses a version 2
proof as Not known, by name, and checks nothing else
(`tests/unit/Guard.Tests.ps1`). No proof is stored: the coordinator writes
each one fresh from GitHub, so no old document needs a change.

## guard-decision v1 -> v2 (2026-12-04, SF-FAIL-BEFORE-PASS-AFTER-1)

**Change.** One new value of `check` in a reason: `testRecord`. The guard
(`Test-SfMergeAllowed`) writes it when main's settings file has a
`testRecord` section, the changed paths need a test record, and the record
does not pass or is Not known. No field changed.

**Why.** A reader that holds the list of checks (the table of refusals that
clear by themselves, `Get-SfGuardRefusalRows`) must know the new check. A
refused reason with no row there needs the owner.

**Old documents.** The step table reads only version 2
(`Test-SfGuardDecisionShape`): a version 1 answer is Not known, and no merge
call is made (`tests/unit/StepTable.Tests.ps1`). No decision is stored: the
guard runs again at each merge call.

## target-settings v2 -> v3 (2026-12-04, SF-FAIL-BEFORE-PASS-AFTER-1)

**Change.** Two additions, both optional. A trusted source can have the
kind `testRecord`: the account whose comment counts as the test record. A
new object `testRecord` switches the test record check on: with no
`testRecord` object, the guard asks for no test record. It holds
`notNeededPaths`, a list of path patterns: a job needs no test record when
every path it changes is on the list. With the object and no list, every
job needs one. The bootstrap writes version 3 for a new settings file, with
neither new part; SF-TEST-RECORD-WRITER-1 writes them.

**Why.** The guard needs to know whose test record counts, and which jobs
need none (a change to documents only). Both are special to one target
(design rule 10), and both must come from main, never from the job's branch.

**Old documents.** `Read-SfTargetSettings` still reads version 2: a version
2 file is a version 3 file with neither new part. A version 2 file that
holds one of them is refused by name, with "Set schemaVersion to 3."
(`tests/unit/Settings.Tests.ps1`). A version 2 file has no `testRecord`
object, so the test record check is off for it, and the readiness check
says so.

The move is the answer for a file of the old version (design section 15).
`ConvertTo-SfSettingsVersion3` moves a version 2 file to version 3: it
changes the version number only, because a version 2 file has neither new
part and no rule gives a value for them. `ConvertTo-SfSettingsNewestVersion`
runs the moves in order, and the bootstrap runs it for a version 1 file,
which goes to version 2 and then to version 3
(`tests/unit/InstallNovice.Tests.ps1`). The schema accepts version 3 only:
it is the form the factory writes. The reader also reads version 2, the
version before, as design section 15 allows, until the update job runs the
move for each target (SF-FACTORY-UPDATE-JOB-1).

## job-status v2 -> v3 (2026-12-04, SF-DONE-MEANS-1)

**Change.** A new required field, `doneMeans`: what "done" means for the job
(design section 4, What "done" means). It holds an `answer` (`written`,
`not-sure` or `none`) and a list of at most three `sentences`. `written` has
two or three sentences. `none` has no sentence. Each sentence is one line of
at most 300 characters. The step table writes the field with every status
(`Build-SfNextStepResult`), and the merge command writes it
(`New-SfMergeCommandStatus`). Each of them copies the field from the status
comment as it was, and writes `none` when the comment had no field. Both
write version 3 only. `Set-SfStatusDoneMeans` stores the decider's answer one
time; the step at intake that calls it is not built
(SF-DONE-MEANS-INTAKE-1). The status writer also refuses a sentence with a
comment marker, a control character or more than 25 words: the schema cannot
check those rules. `ConvertFrom-SfStatusComment` refuses a comment that holds
such a sentence, by name. The job then waits for the owner, and no step
writes over the comment.

**Why.** No job ticket said what "done" means, so the builder, the reviewer
and the security reviewer each read the item file alone. The sentences must
come from a source that the factory trusts. Any account with write access
can change the issue text. The status comment counts only from a coordinator
source of the settings file. That source has a limit today: a builder that
runs in a cloud scheduled task posts as a coordinator source, so it can
change the sentences, until SF-COORDINATOR-SOURCE-1 is done. So the reviewer
templates say that a sentence never changes a rule, a check or the verdict.

**Old documents.** `ConvertFrom-SfStatusComment` still reads versions 1 and
2: an older document is a version 3 document with the `doneMeans` answer
`none` (and the count 0 for version 1). It is checked against the one schema
that way, after a check that it holds no field of a later version, and it
comes back as it was written. A version 1 or 2 document with `doneMeans`,
and any other version, is Not known, by name. `Get-SfStatusDoneMeans` reads
an older document as Not known: no decider wrote the sentences. The step
table and the merge command write version 3 at their next status write. The
app shows a document of version 1, 2 or 3, and does not show the field
(SF-DONE-MEANS-OWNER-1). The item said that a reader refuses the old version
by name. This change does not do that: every job ticket that has a version 2
comment would then be Not known, and the coordinator never writes over a
comment that it cannot read. Tests: `tests/unit/DoneMeans.Tests.ps1` (the
fixture `tests/fixtures/job-status/version-2.json`),
`tests/unit/JobStatusComment.Tests.ps1`, `tests/unit/StepTable.Tests.ps1`,
`tests/unit/MergeCommand.Tests.ps1`, `tests/unit/Coordinator.Tests.ps1` and
`tests/js/app.test.js`.

## worker-script-result v1 new (2026-11-30, SF-WORKTYPE-SCRIPTS-1)

**Change.** A new schema: what a start, status or stop script of a work
type writes (design section 7, How a worker starts). It holds the script,
the work type, the job ticket, the kind, the round and the start commit of
its input, a `result` from a fixed set for each script, a `reason` (required
for `refused`, `failed` and `not-known`) and an optional `workerId`. A
script writes it; `ConvertFrom-SfWorkerScriptResult` reads it.

**Why.** The registry named three scripts for each work type, and nothing
said what a script answers. The document crosses from a script to the part
that ran it (CLAUDE.md hard rule 1).

**Old documents.** None: no script exists yet. The reader refuses any other
schema version by name, and a document for another worker than the input, as
Not known (`tests/unit/WorkerScripts.Tests.ps1`). SF-MODEL-CHOICE-1 adds the
model that the worker used, with version 2.

**The version after the review.** The review of this item found that `job`
had `minimum: 1` and no `maximum`. A number too big for the reader's cast
made the reader stop. `job` now has `maximum: 9999999999`, the largest issue
number that the coordinator takes. The version stays 1: version 1 was never
on `main`, no script exists, and no document of the first form was written.
A later change to this schema takes version 2.

## worker-script-input v1 new (2026-11-30, SF-WORKTYPE-SCRIPTS-1)

**Change.** A new schema: what a start, status or stop script of a work
type gets (design section 7, How a worker starts). It holds the script name,
the repository, the job ticket, the work type, the kind, the round, the
start commit, the rules commit and the job's branch. The rules commit is a
commit id for a reviewer and a security reviewer, and null for a builder.
`New-SfWorkerScriptInput` writes it from the coordinator's start record; a
script reads it.

**Why.** The start record is plain lines with no schema
(SF-START-RECORD-SCHEMA-1), and each script would read them in its own way.
The document crosses from the part that runs a script to the script
(CLAUDE.md hard rule 1).

**Old documents.** None: no script exists yet. A script refuses a version it
does not know with exit code 2. The writer refuses a start record that the
schema does not accept (`tests/unit/WorkerScripts.Tests.ps1`).
SF-MODEL-CHOICE-1 adds the model and the effort, with version 2.

**The version after the review.** `job` got `maximum: 9999999999`, as in
`worker-script-result` (above), for the same defect. The version stays 1,
for the same reason: version 1 was never on `main`.

## job-status v1 -> v2 (2026-11-29, SF-READ-WAIT-1)

**Change.** A new required field, `failedReadRuns`: the coordinator runs in a
row with a failed read for the job, from 0 to 3 (design section 14.1). The
step table writes it with every status (`Build-SfNextStepResult`): the count
plus 1 for a run with a failed read, and 0 for a run whose reads all work.
The merge command writes 0 (`New-SfMergeCommandStatus`). Both write version
2 only.

**Why.** A short GitHub outage made every job it touched wait for the owner.
A failed read now waits for the next run, and only 3 runs in a row reach the
owner. The count must live on GitHub (CLAUDE.md hard rule 3), and the status
comment is the one document the coordinator rewrites for each job.

**Old documents.** `ConvertFrom-SfStatusComment` still reads version 1: a
version 1 document is a version 2 document with the count 0. It is checked
against the one schema that way, after a check that it holds no
`failedReadRuns`, and it comes back as it was written. A version 1 document
with the field, and any other version, is Not known, by name. The step table
reads the count of a version 1 comment as 0 (`Get-SfStatusFailedReadRuns`)
and writes version 2 at its next status write; the merge command does the
same. The app shows a version 1 or a version 2 document. Tests:
`tests/unit/JobStatusComment.Tests.ps1` (the fixture
`tests/fixtures/job-status/version-1.json`), `tests/unit/StepTable.Tests.ps1`,
`tests/unit/MergeCommand.Tests.ps1`, `tests/unit/AppSnapshot.Tests.ps1` (the
snapshot sample holds both versions) and `tests/js/app.test.js`.

## app-session v1 new (2026-11-29, SF-APP-LOCAL-1)

**Change.** A new schema for the answer of `Start-SfApp` to
`POST /api/session`: `schemaVersion` and `session`, the session token of the
run. The server writes it with `New-SfAppSessionAnswer`, once in a run; the
page reads it with `openServerSession` and keeps the token in
`sessionStorage`.

**Why.** The independent review found that a cookie is not kept apart by port
(RFC 6265, section 8.5), so a session token in a cookie could reach another
program on 127.0.0.1. The token now goes from the server to the page in this
document, and back in the header `X-Sf-Session` (design section 11, The local
server).

**Old documents.** None: no document of this kind existed before. The page
reads a document with another version, or a token of another shape, as no
session, and shows Not known (tests/js/app-server.test.js).

## app-action v1 new (2026-11-29, SF-APP-LOCAL-1)

**Change.** A new schema for the owner action that the app sends to
`Start-SfApp` as the body of `POST /api/action`. It holds `schemaVersion` and
`action`, one of `pause` and `resume`. The page writes it, and the server
reads it with `ConvertFrom-SfAppActionRequest`.

**Why.** The owner action crosses from the page to the module (CLAUDE.md hard
rule 1). The document names no issue, label or path, so a page cannot make
the server write anywhere but the control issue (design section 11, The local
server).

**Old documents.** None: no document of this kind existed before. The server
refuses any other version, any other action and any field it does not know,
and writes nothing (tests/unit/AppServer.Tests.ps1).

## app-action-answer v1 new (2026-11-29, SF-APP-LOCAL-1)

**Change.** A new schema for the answer of `Start-SfApp` to one app action:
`action`, `result` (`done`, `refused` or `not-known`), `paused` (true, false,
or null for Not known) and `lines`, the sentences the page shows. The server
writes it with `New-SfAppActionAnswer`.

**Why.** The answer crosses from the module to the page (CLAUDE.md hard rule
1). A write that GitHub took is not proof that the pause is on: the answer
says done only after the server read the control issue again (hard rule 13).

**Old documents.** None. The page shows Not known for an answer with another
version or a result it does not know (tests/js/app-server.test.js). The
Pester tests check each answer the server writes against this schema.
## work-types v1 -> v2 (2026-11-29, SF-INSTALL-NOVICE-1)

**Change.** The proof field takes a third value, `not-built`: the factory
has no code for that choice, so no owner can accept it and routing and the
role check never use it. Three new optional fields on each entry: `needs`
(what the owner must have for the entry to be on), `agentFile` (the agent
definition the bootstrap writes, its path and role) and `measuredBy` (the
probe items that measured a to-prove entry in a sandbox). The bootstrap's
catalogue and the two samples are version 2. The catalogue marks the Azure
Functions app coordinator `not-built` until SF-FUNCTION-FALLBACK-1 builds
it. The bootstrap writes version 2 registries.

**Why.** The bootstrap accepted a coordinator with no code: an owner with only
GitHub Copilot who accepted the Azure Functions app got a plan with no stop,
and the fixed list in the code gave that app the need "none". Adding a work
type needed code in two fixed lists of the bootstrap. The `-Tools` choice
needs to know which to-prove choices a sandbox measured (architecture review
SF-ARCH-REVIEW-1, Q5.1, Q5.3, Q6.3).

**Old documents.** `ConvertFrom-SfWorkTypeRegistry` still reads version 1: a
version 1 document has none of the new fields and no `not-built`, and it is
checked against the version 2 schema with its version read as 2. A version 1
document that has a version 2 field, and any other version, is Not known,
by name. A registry the bootstrap wrote before this change stays as it is.
`tests/unit/InstallNovice.Tests.ps1` holds the version 1 reads and refusals
and the catalogue; `tests/unit/Registry.Tests.ps1` holds the unknown version.

## target-settings v1 -> v2 (2026-11-29, SF-MERGE-PROOF-2)

**Change.** Three new required fields. `owners` lists the GitHub accounts of
the owner. `controlIssue` is the number of the control issue, or null until
the owner names one. `versionInWork` is the version being worked on, x.y.z,
or null when no version is in work. The bootstrap writes version 2: the
account `gh` runs as is the one owner, and the other two are null, each with
a line in Your actions. The owner changes the file through the app.

**Why.** The merge proof had no home for the pause, the release stop and the
version in work, so the guard refused every merge as Not known
(SF-MERGE-PROOF-1). The pause and the release stop are now labels on the
control issue. A label counts only when an owner set it, so the file must
name the owners (design section 4, The control issue; section 8).

**Old documents.** `Read-SfTargetSettings` refuses a version 1 file by name.
Its sentence says to add `owners`, `controlIssue` and `versionInWork`, and to
set `schemaVersion` to 2. A refused file makes every proof that needs the
settings Not known, so the guard refuses the merge and the job waits for the
owner. The bootstrap stops on a target's own version 1 file, with that
sentence. `tests/unit/Settings.Tests.ps1` holds the refusal, the new fields
and the three samples.

## merge-proof v1 -> v2 (2026-11-29, SF-MERGE-PROOF-1)

**Change.** Each CI result run in `ciResult` and `mainCiResult` now says
the GitHub App that made it (`app`, the check run's app slug) and the
workflow file of its run (`workflowPath`). Two new fields: `ciWorkflowPath`,
the one workflow file on main that has the CI result job, and `ciResultJob`,
that job as the head commit holds it (found, the jobs it does not need, and
if it runs with `if: always()`). `ciResult` and `mainCiResult` also hold
`workflowRuns`: every workflow run of the commit, with its workflow file and
its result. The coordinator writes the proof with
`Get-SfMergeProofJson`; the guard reads it.

**Why.** A version 1 proof gave no way to tell a CI result run from GitHub
Actions in the target's own CI from a run that another GitHub App, or a
workflow the branch added, made with the same name (security pass note on
SF-GUARD-1). A job added to the CI after the bootstrap could also fail
outside CI result (SF-CI-RESULT-NEEDS-1). The guard now counts only runs
that GitHub Actions made in the CI workflow, and refuses when the CI result
job does not need every other job.

**Old documents.** No writer made version 1: SF-MERGE-PROOF-1 is the first
writer. The guard refuses a version 1 proof as Not known, by name, and
checks nothing else. `tests/unit/Guard.Tests.ps1` holds that refusal and the
two samples; `tests/unit/MergeProof.Tests.ps1` checks every document the
writer makes against the schema.

## app-snapshot v1 new (2026-11-29, SF-APP-1)

**Change.** New schema `schemas/app-snapshot.schema.json`: what the
Software Factory app shows, read from GitHub at one time. The tool
`tools/Export-SfAppSnapshot.ps1` writes it; the app's snapshot source
(`src/app/external/data.js`) reads it. It holds one entry for each
repository: the job tickets with their labels and their status comment as
the factory's reader left it (ok, none or not-known, with the reason), the
pull requests that close a job ticket with the CI result runs on their head
commit, the settings file and the work-type registry as their readers left
them, and the result and time of each read.

**Why.** CLAUDE.md hard rule 1: the snapshot crosses from a tool to the app.
A read that failed is null with its reason, so the app can show Not known
and never an empty list (hard rule 13). The status, settings and registry
documents keep the reader's own answer, so the app never reads a document
that the factory's reader refused.

**Old documents.** No earlier version exists. The app's snapshot source
refuses a document of any other `schemaVersion`, by name, and the tool does
not write over one. `tests/unit/AppSnapshot.Tests.ps1` checks every document
the writer makes against the schema, and `tests/js/app-data.test.js` reads
the sample.

## guard-decision v1 new (2026-11-28, SF-GUARD-1)

**Change.** New schema `schemas/guard-decision.schema.json`. The guard
(`Test-SfMergeAllowed`) writes it for each merge proof: `allow` or `refuse`,
the exact head commit, the pull request number, and every reason. A reason has
a check code, an outcome (`refused` or `notKnown`) and a plain sentence.

**Why.** CLAUDE.md hard rule 1: the guard's answer crosses from the guard to
the coordinator, the status comment and the app. The schema holds the rules
that every reader trusts: `allow` has no reason and names a commit; `refuse`
has at least one reason; Not known is its own outcome (hard rule 13).

**Old documents.** No earlier version exists. `tests/unit/Guard.Tests.ps1` checks
every decision the guard writes against the schema, and checks that the guard
answers each merge proof sample with the guard decision sample of the same
name.

## merge-proof v1 new (2026-11-28, SF-GUARD-1)

**Change.** New schema `schemas/merge-proof.schema.json`. The coordinator
writes it from GitHub; the guard reads it. It holds the pull request number,
the head commit and each proof the guard checks: the CI result runs on the
head and on main, the review, the changed files (each path, and the old path
of a renamed file), the security pass, the layer-2 scan, the merge base, the
labels, the pause, the version, the release stop, and the target's settings
file as its document. A found record (review, security pass, layer-2 scan)
names its commit and its source: the kind, the login and the GitHub App, in
the shape of a trusted source of `target-settings`. The risky paths and the
trusted sources come only from that settings document. A null value means the
writer could not read that proof.

**Why.** CLAUDE.md hard rule 1: the proof crosses from the coordinator to the
guard. A null for "could not read" and `found: false` for "read, and none
exists" keep Not known apart from a refusal (hard rule 13). The source and the
trusted list stop a comment with the same words from another account, or for
another commit, from counting as a verdict.

**Old documents.** No earlier version exists. The guard refuses a proof of any
other `schemaVersion` as Not known, and refuses a field it does not know.
`tests/unit/Guard.Tests.ps1` checks the samples against the schema.

## job-status v1 new (2026-11-28, SF-STEP-TABLE-1)

**Change.** New schema `schemas/job-status.schema.json`: the one status comment
on a job ticket, as data (design section 4). It holds the state, the round,
the work type, the CI runners, the review and security verdicts and the CI
result on the head commit, whether the owner is needed, a plain reason, and for
a merge the commit checked with the links to the review and the CI run. The
coordinator writes it from the step table's output (`Get-SfNextStep`) through
`ConvertTo-SfStatusComment`, as one fenced json block between the markers
`<!-- software-factory:job-status -->` and `<!-- /software-factory:job-status -->`.
`ConvertFrom-SfStatusComment` reads it back and reads nothing after the end
marker (Claude Code adds a footer to every comment a routine posts).

**Why.** CLAUDE.md hard rule 1: the status comment crosses from the
coordinator to the guard and the app, so it needs a contract before it has a
writer.

**Old documents.** No earlier version exists. The reader refuses any other
`schemaVersion` by name and the job waits for the owner; the step table never
writes over a status comment it cannot read. Tests:
`tests/unit/JobStatusComment.Tests.ps1`, `tests/unit/StepTable.Tests.ps1`, and
the two samples in `tests/unit/Schemas.Tests.ps1`.

## work-types v1 new (2026-11-28, SF-REGISTRY-1)

**Change.** New schema `schemas/work-types.schema.json`: the work-type
registry of one target (design section 7). It holds one entry for each choice
of each role of design section 3a. Each entry has its key, name, roles,
product, model, where it runs, what it can take, its CI runners, what pays for
it, on or off, proven or to prove, whether the owner accepts it unproven, and
its start, status and stop scripts. A builder entry also has its limit with
the reason, and its place in the routing order. The bootstrap writes it as
`.factory/work-types.json` in the target, and the owner changes it through the
app. `ConvertFrom-SfWorkTypeRegistry` reads it.

**Why.** CLAUDE.md hard rule 1: the registry crosses from the owner and the
bootstrap to the coordinator and the app, so it needs a contract before it has
a writer.

**Old documents.** No earlier version exists. The reader refuses any other
`schemaVersion` by name, and names a missing field. Tests:
`tests/unit/Registry.Tests.ps1`, and the samples `work-types.json` and
`work-types.copilot-only.json` in `tests/unit/Schemas.Tests.ps1`.

## target-settings v1 new (2026-11-28, SF-SETTINGS-1)

**Change.** New schema `schemas/target-settings.schema.json`: what is special
to one target (design section 9). The bootstrap writes it as
`.factory/settings.json` in the target, and the owner changes it through the
app. `Read-SfTargetSettings` reads it for the coordinator, the guard and the
decider. It holds the risky paths, the version limits, the paid tests, the CI
runners, the release steps, the builder share for later versions, whether the
factory merges by itself, who makes the merge call (`mergeCall`), the spend
limits, the trusted sources (`trustedSources`: the accounts whose comments
count as the factory's own) and the coordinator's lock issue and Azure
region. It holds no role choices: the work-type registry holds those. A path
pattern that can never match a path is refused by the schema and the reader.
Samples: `target-settings.json` (the sandbox, with a public repository),
`target-settings.minimal.json` (the required fields only) and
`target-settings.azure-functions.json` (the Azure Functions app makes the
merge call, with no lock issue).

The independent review changed v1 before it reached `main`, so no version
was bumped: `roles` was removed, `trustedSources` and `mergeCall` were added,
`coordinator` and its lock issue became optional (the coordinator settings
are checked against the registry's choice), and the path pattern rule became
strict.

**Why.** Design rule 10: the factory names no target, so every target fact is
a setting. Before this item the factory had no place for them.

**Old documents.** None: this is the first version. The reader refuses any
other `schemaVersion` by name and reads nothing else of that file.
`tests/unit/Settings.Tests.ps1` holds the reader and the schema to each
other, field by field, and `tests/unit/Schemas.Tests.ps1` checks the three
samples.
