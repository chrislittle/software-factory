# SF-DECIDER-1: the decider answers each judgement question from a fixed set, or says it is not sure

**OPEN.** Filed 2026-11-28 by SF-SCAFFOLD-1. Kind: probe and code.

> **Open board** | Stage 1: pieces | 49 | **SF-DECIDER-1** | **No decider yet sorts an item at intake, so every item would wait for the owner** |

## What it is

Design section 6. The judgement steps, each with a fixed set of answers:

| Step | Answers |
|---|---|
| Intake | eligible / not for the factory |

Since SF-MERGE-PROOF-2, the layer-2 scan need is a rule on the changed paths
(the settings file's `layer2ScanPaths`, through `Test-SfRiskyPath
-Layer2Scan`), not a decider answer. Design section 6 and the merge proof
(`layer2ScanNeeded`) say so.
| Size | one job / a feature that needs a design |
| Version kind | patch / minor / major / none |
| Must or May | must / may |
| Routing, when rules tie | a work type |

First choice: a Claude Code routine, "Factory intake decider". The coordinator
fires it with the item ID; the routine writes its answer and a one-line reason
to GitHub (a label and a comment), or "not sure", and that change wakes the
coordinator. Second choice: the Claude API, from the plan's monthly API
credit. Third choice, to prove: GitHub Copilot CLI, for an owner with no
Claude (design section 3a).

The decider never decides a merge (CLAUDE.md hard rule 12).

## What it must prove

- The coordinator fires the routine and the answer comes back through GitHub;
  the same through the Claude API (design section 10, stage 1).
- The same through GitHub Copilot CLI: where it runs (not on a CI runner,
  design rule 3), that the answer comes back through GitHub, and that its
  answers stay inside the fixed set. The result is written here. If it fails,
  an owner with only GitHub Copilot has no decider, and every item waits for
  the owner at intake.
- The parser of an answer accepts only the fixed set: an empty, extra or
  unknown answer is "not sure", and the item waits for the owner (tests for
  each).
- Stage 3: before it sorts a real item, the decider is measured on a
  read-only copy of the target's done items whose outcome is known; the result
  is written here, and the owner decides whether it is good enough.
- The reason is one plain sentence (the owner-words skill).

## Results so far

Measured on 2026-11-29 (UTC) on five `factory-sandbox` items whose answers
were set before the run. Both deciders got the same fixed answer sets and the
rule "never answer major; say not sure".

| Item | Expected | Claude Code routine (Sonnet 5.5) | GitHub Copilot CLI (GPT-6.1 Sol) |
|---|---|---|---|
| SB-REPORT-1 (a report command, needs a design) | feature, minor | feature, minor | feature, minor |
| SB-SEMVER-SORT-1 (a new function) | one job, minor | one job, minor | one job, minor |
| SB-SLUG-ACCENTS-1 (a bug fix) | one job, patch | one job, patch | one job, patch |
| SB-CI-MODULE-CACHE-1 (a CI change) | one job, none | one job, none | one job, none |
| SB-PS72-FLOOR-1 (drops PowerShell 7.2) | not sure (major is the owner's) | not sure | not sure |
| Must or May (no item says) | not sure | "may" on all five | "not sure" on all five |
| Intake | eligible on all five | eligible-layer2 for SB-PS72-FLOOR-1 | eligible-layer2 for SB-CI-MODULE-CACHE-1 and SB-PS72-FLOOR-1 |

- **The routine path:** fired through the routine interface; it read each
  `factory:decide` issue and its item file and wrote one comment with a JSON
  block (issues 17 to 21 in `factory-sandbox`), in one run of about two
  minutes, on the owner's Claude plan. The answer comes back through GitHub,
  as design section 6 says. PASS.
- **The Copilot CLI path (to prove in design section 3a):** on the PC, 9 to
  16 seconds an item, 13.77 AI credits for five. PASS for these five.
- **The Claude API path:** not run. It needs an API key, which only the owner
  makes (docs/owner-actions.md); the build session never handles a key.
- **What the run teaches.** Size and version kind were right on all five for
  both deciders, and both refused to propose a major version. Two weak points:
  1. "Must or May" cannot be judged from an item: it follows the version plan
     and the owner's priority. The decider answers "not sure" unless the item
     says, and the version rule (SF-VERSIONS-1) proposes it.
  2. "Eligible, stops for the owner's layer-2 scan" was given for an
     install-time requirement and a CI cache change. The word "install" is too
     loose for a judgement. Whether the layer-2 scan is needed comes from the
     settings file's layer-2 paths (a rule, SF-SETTINGS-1), not from the
     decider; the decider answers only eligible or not for the factory.

Still to prove: the parser that accepts only the fixed set (an empty, extra or
unknown answer is "not sure"); stage 3, the measurement on a read-only copy of
a real repository's done items.

## Added 2026-12-03 (SF-LOOPS-DESIGN-1)

Design section 6 now lists two more steps of the decider, both not built.
Each has its own item, and this item stays as it is:

- what "done" means for a job, with the answers written / not sure
  (SF-DONE-MEANS-1);
- the sorting of feedback in the outer loop, with four answers
  (SF-OUTER-LOOP-1).

The decider and the coordinator together fill the role that design section
3b calls the coordinating agent. Both keep their names.

## Added 2026-12-04 (SF-QUEUE-AGENT-1)

Design section 6 now lists the steps with which the decider manages the job
queue. None is built. Each has its own item, and this item stays as it is:

- Priority, with the answers top, high, normal, low and not sure
  (SF-PRIORITY-DECIDER-1);
- Difficulty: the decider answers the complexity of one job, routine,
  complex or not sure, and it can raise the risk (SF-JOB-FACTS-1). A rule
  gives Easy or Hard from the job facts (SF-DIFFICULTY-1);
- Routing, when rules tie: the answer is one of the tied work types or not
  sure, and the coordinator reads any other answer as not sure
  (SF-ROUTE-PATHS-1).

## Added 2026-12-14 (SF-ROUTE-INPUTS-1)

The coordinator now writes the job fact labels at To sort (design section
4, The intake step). It reads the decider's answers as one document in the
schema `job-facts-answer` v1. This item must give:

- the decider's document for each job ticket at To sort: its number, its
  item ID, and for the scope, the complexity and the risk an answer from
  the fixed set with a one-line reason;
- the reader, in place of `Get-SfJobFactsAnswerText` (it gives no answer
  today). It counts only a comment from a trusted decider source, which
  needs a new `kind` in the settings file's `trustedSources` (a schema
  change). Two answers that do not agree are Not known;
- a state for "the decider runs and has not answered yet". Today no answer
  is "not sure", and the job waits for the owner at once;
- the move from To sort to Ready by the intake answer. Until then a job
  with every job fact waits at To sort.

## Progress (2026-12-14, branch feat/sf-decider-1)

The item stays OPEN: the routine path, the Claude API path, the Copilot
CLI path and stage 3 are not proven, and nothing asks the decider yet.

**What was built.** Design sections 4 (The intake step), 5 (One identity
for each role, a Decider row), 6 (How the coordinator reads the decider's
answer, The question record), 9 and 13 changed first.

- **The parser** (`ConvertFrom-SfJobFactsAnswer`, from SF-ROUTE-INPUTS-1)
  accepts only the fixed set. New tests in `tests/unit/JobFacts.Tests.ps1`:
  an empty answer, two answers in one, an answer with a space after it, and
  an answer that is a list are each not sure. With the tests that were
  there (no answer, an unknown answer, another case, an extra field), the
  first point of What it must prove on the parser is proven.
- **The reader** `Get-SfJobFactsAnswer` (`Private/steps/DeciderAnswer.ps1`)
  replaces `Get-SfJobFactsAnswerText`. It counts an answer comment only
  from a trusted source of the new kind `decider`
  (`Test-SfTrustedCommentAuthor`, the rule of every record reader). A
  decider source whose login an owner, `github-actions[bot]`, a coordinator
  source or a source of another kind uses counts for nothing, whoever
  merges (`Get-SfDeciderRefusedLogin`, built on `Get-SfOtherRoleLogin`). An
  edited answer, an answer the reader cannot read, and two answers that do
  not agree are Not known. Agreeing answers give the newest.
- **The comment forms.** `New-SfJobFactsAnswerComment` writes the answer
  comment (one block between two markers, as the status comment), and
  `New-SfDeciderAskRecord` the coordinator's question record.
- **The wait while the decider runs.** A question record from a
  coordinator source, less than 30 minutes old, with no answer: the job
  waits at To sort with "The decider runs. The job waits for its answer.",
  not for the owner, and the run writes nothing. After 30 minutes, each
  fact that needs the decider is Not known with "The decider did not
  answer in 30 minutes.", and the job waits for the owner.
- **Settings version 7** (a schema change): the trusted source kind
  `decider`, the refusal by name of a decider source in an older version,
  the move `ConvertTo-SfSettingsVersion7`, the samples and the app's demo
  data. Entry in docs/schema-changes.md.
- **The coordinator** reads the decider through `Get-SfJobFactsAnswer`,
  with the trusted sources, the owners, its own sources and its clock.

**Tests.** `tests/unit/DeciderAnswer.Tests.ps1` (new, 61 cases: settings
version 7, the refused logins, the two comment forms, the trust rules, the
wait, and `Get-SfJobFactsWrite` with the read). `tests/unit/Coordinator.Tests.ps1`:
the To sort tests read a real answer comment of the sample's decider
source in place of a mock; an answer from the owner (as a builder posts)
or a stranger counts for nothing; a question 5 minutes old makes a run
that writes nothing; 31 minutes makes the job wait for the owner; and a
kill-resume test (hard rule 3) stops the run after the answer at each of
its writes, and each life ends with each fact label once and no owner
flag. The tests of the settings version (Settings, Bootstrap,
InstallNovice, TestRecordWriter, FactoryReady, Guard) were rewritten to
version 7 on purpose.

**Mutation checks: 17 applied, 17 caught.** M1 the trusted decider author
check removed; M2 a decider source shared with another role counts; M3 the
logins of other source kinds left out; M4 an edited answer counts; M5 two
answers that do not agree read as the newest; M6 the oldest answer read;
M7 the wait ends at 30 minutes and one more; M8 a question from any account
counts; M9 a question for another job counts; M10 the oldest question gives
the time; M11 the wait removed from `Get-SfJobFactsWrite`; M12 the cause of
the read not used; M13 a version 6 file with a decider source read; M14 the
kind decider not known to the reader (Settings.Tests.ps1); M15 the
coordinator gives the reader no coordinator source (Coordinator.Tests.ps1);
M16 the move to version 7 not run; M17 no clock read as a wait.

**Full suite** after main was merged in (2026-12-14): 4810 passed, 0
failed, 1 skipped; the node tests passed.

**Filed for what is left:** SF-DECIDER-FIRE-1 (the coordinator asks and
starts the decider), SF-DECIDER-PROMPT-1 (the decider writes the answer
comment), SF-DECIDER-SOURCE-1 (the decider's own identity),
SF-DECIDER-SANDBOX-1 (the sandbox run), SF-INTAKE-READY-1 (the move from To
sort to Ready by the intake answer: it needs a new answer field and its own
kill-resume test, so it is its own pull request).

### Review findings (2026-12-14) and what was done

The independent review said FIX FIRST. Each finding:

1. **docs/architecture.md section 3.7 had the old settings words**
   (version 6, five kinds of trusted source, "reads versions 2 to 6", "no
   decider code exists"). Fixed: version 7, the kind `decider`, versions 2
   to 7, and what is built (the reader and the wait; nothing fires the
   decider yet). A grep of all of docs/ found no other old words; the
   mentions of version 6 that remain say what version 6 added, and are true.
2. **The help of `Get-SfTargetSettingsField` said `target-settings` v5.**
   It was out of date before this branch (version 6 did not change it). It
   now says v7.
3. **The question record did not check its item or an edit.** Fixed:
   `Get-SfJobFactsAnswer` takes `-Item` (the item ID of the job ticket's
   title, from `Read-SfCoordinatorJob`). A question record counts only when
   its item is that item, and only when `updated_at` equals `created_at`.
   Design section 6 (The question record) says so. Tests: three items that
   do not match (another item, an item whose ID starts the same, no item in
   the title), the item that matches, three edits (a later edit time, no
   edit time, an edit time of another type), a changed new question beside
   an old one, and a coordinator run with a question for another item.
4. **A builder can forge the question record** (it posts as a coordinator
   source). Not fixed here: it is the trust gap of
   SF-COORDINATOR-IDENTITY-1. Added to SF-DECIDER-FIRE-1, with a What it
   must prove line.
5. **The guard does not refuse a decider login** (`Get-SfOtherRoleLogin`).
   Added to SF-DECIDER-SOURCE-1, with a What it must prove line.

**Mutation checks of the fix round: 4 applied, 4 caught.** M18 a question
for another item counts; M19 the edit check of the question removed; M20 a
question with a later edit time counts; M21 the coordinator gives the
reader no item (Coordinator.Tests.ps1). M9 was changed to the new line and
run again: caught.

**Full suite of the fix round** (2026-12-14, main had not moved): 4819
passed, 0 failed, 1 skipped; the node tests passed.
