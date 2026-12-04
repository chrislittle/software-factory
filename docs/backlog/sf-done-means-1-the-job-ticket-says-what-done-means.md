# SF-DONE-MEANS-1: no job ticket says what "done" means, so each verifier checks against its own reading of the item

**DONE 2026-12-04.** PR: feat/sf-done-means-1. Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. The scope freeze lets it through before SF-FLOWS-1 (design section 14.10).

> **Open board** | Closed since this list was last checked | 1 | **SF-DONE-MEANS-1** | 2026-12-04. **The status comment of a job ticket holds what "done" means, and the start record gives the sentences to each worker; the step that asks the decider is its own item** |

## What is wrong

Design section 3b, The inner loop. The owner's judgement goes into what
"correct" means, and into nothing else at the seam (design section 12,
decided 2026-12-03). Today nothing on a job ticket says what "done" means.
The builder, the reviewer and the security reviewer each read the item file
and decide alone. A fix that passes the tests can still miss what the item
asked for.

## What to build

- At intake, the decider writes two or three plain sentences that say what
  "done" means for the job. This is one more step of the decider (design
  section 6), with the answers written / not sure. SF-DECIDER-1 is the
  decider, and SF-INTAKE-1 makes the job ticket: this item adds to both and
  repeats neither.
- The sentences follow the owner-words skill: one fact in each sentence, at
  most 25 words, real terms only.
- The start record of each worker gives the sentences to the worker. The
  builder builds to them. The reviewer and the security reviewer check the
  change against them, and the review report says which sentence a finding
  is about.
- If the decider is not sure, the job waits for the owner. The owner sees
  the proposed sentences as a judgement question (SF-JUDGEMENT-QUESTIONS-1)
  and chooses or changes them. In every other case the owner does not see
  them in Your actions.
- The sentences are text for the verifiers. The guard never reads them as
  proof (CLAUDE.md hard rule 12).

## To decide in the design first

- Where the sentences are stored: in the status comment (schema
  `job-status`, a `schemaVersion` bump) or in the issue text. The issue text
  can be edited by any account with write access
  (SF-JOB-TICKET-ITEM-PATH-1 has the same problem for the item path), so
  the status comment from the coordinator's trusted source is the
  recommendation.
- What happens when the item file changes after intake.

## What it must prove

- The design change in `docs/design.md` sections 4 and 6 first.
- The schema change with a `schemaVersion` bump, a sample, an entry in
  `docs/schema-changes.md` and a contract test. A reader refuses the old
  version by name.
- A Pester test: intake with a decider answer "written" stores exactly the
  sentences that the decider gave, and a second run stores them once (a
  kill-resume test, CLAUDE.md hard rule 3).
- A Pester test: a decider answer "not sure", an empty answer, or an answer
  with more than three sentences makes the job wait for the owner. It is
  never read as written (CLAUDE.md hard rule 13).
- A Pester test: the start record of the builder, the reviewer and the
  security reviewer each hold the stored sentences, read from the trusted
  source only. A sentence in a comment from another account is not used.
- A test that the guard's decision is the same with and without the
  sentences.
- A mutation check on each rule, and one run in `factory-sandbox`: a job
  ticket shows its sentences, and the review report names them.

## Done (2026-12-04)

### What changed

- **The design first.** `docs/design.md` section 4 has a new part, What
  "done" means. It answers the two questions of "To decide in the design
  first". The status comment holds the sentences, because it counts only
  from a coordinator source. If the item file changes after intake, the
  sentences stay, and the reviewer writes a finding
  (SF-DONE-MEANS-ITEM-CHANGE-1). Sections 3b and 6 point to it.
- **The contract.** Schema `job-status` is version 3, with the required
  field `doneMeans`: an answer (`written`, `not-sure`, `none`) and at most
  three sentences. Both samples, a new fixture
  `tests/fixtures/job-status/version-2.json`, and an entry in
  `docs/schema-changes.md`.
- **The rules, as pure functions**
  (`src/SoftwareFactory/Private/steps/DoneMeans.ps1`):
  - `ConvertTo-SfDoneMeans` reads the decider's answer. Only "written" with
    two or three good sentences is written. Every other answer is not sure,
    with a plain reason for the owner.
  - `Set-SfStatusDoneMeans` stores the answer in a status document one
    time. The first answer stays.
  - `Get-SfStatusDoneMeans` and `Get-SfDoneMeansFromStatusComment` read it
    back. A field that is missing or that breaks a rule is Not known.
- **Every status write keeps the field.** The step table (three places in
  `Get-SfNextStep.ps1`) and the merge command copy `doneMeans` from the
  status comment as it was.
- **The start record** of the builder, the reviewer and the security
  reviewer has the line `What "done" means:` and the sentences, or
  `What "done" means: Not known.` and why. The coordinator takes them from
  its own status comment only.
- **The status comment** shows the sentences in its plain lines.
- **The agent templates** (`Templates/bootstrap/agents/`): the reviewer and
  the security reviewer check the change against the sentences, write a
  second report line, and start a finding about a sentence with
  `Sentence <n>:`. The builder builds to the sentences.
- **The app** accepts a status comment of version 3. It does not show the
  field. The demo data is version 3.

### What this item did not do, and why

- **"A reader refuses the old version by name."** The reader still reads
  versions 1 and 2, as the answer `none`. A reader that refuses version 2
  makes every job ticket with a version 2 comment Not known, and the
  coordinator never writes over a comment that it cannot read. Those jobs
  would wait for the owner with no way on. The reader refuses by name a
  version that it does not know, and an old version that holds the new
  field. `docs/schema-changes.md` says the same.
- **No decider and no intake exist** (SF-DECIDER-1, SF-INTAKE-1). So no
  code calls `Set-SfStatusDoneMeans` yet, and every job has the answer
  `none`. The tests for "intake with a decider answer" run that function.
- **The guard is not changed.** The test for the guard runs the merge proof
  and the guard on the same answers with three `doneMeans` fields.

### Tests

- New: `tests/unit/DoneMeans.Tests.ps1`. The answer of the decider; the
  answer stored one time, with kill-resume tests; the reader; the schema and
  the status comment; the start record of each worker; each status write of
  the step table.
- `tests/unit/Coordinator.Tests.ps1`: the three start records hold the
  sentences of the coordinator's status comment, and none from another
  account or from the issue text; Not known with only another account's
  comment, and with two status comments.
- `tests/unit/MergeCommand.Tests.ps1`: the merged status keeps the field;
  versions 1 and 2 become version 3; the guard gives the same decision, and
  the merge proof is the same text, with the sentences, without them and
  with a not sure answer, for an allow and for a refusal.
- `tests/unit/Bootstrap.Tests.ps1`: each agent template names the lines
  that the start record writes (read from the writer), and says what to do
  with Not known.
- `tests/js/app.test.js`: the app shows a version 2 and a version 3 status
  comment, and refuses version 4.
- Changed on purpose, each with a comment: the tests that named version 2
  as the newest version (`JobStatusComment.Tests.ps1`, `StepTable.Tests.ps1`,
  `Coordinator.Tests.ps1`, `MergeCommand.Tests.ps1`), and the fixture
  `security-pass-stall.json`.

### Mutation checks

MUTATION-RESULTS

### The full suite

SUITE-RESULT

### Not checked

- No run in `factory-sandbox`: no decider writes sentences yet. The run is
  in SF-DONE-MEANS-INTAKE-1.
- No code checks the form of a sentence (one fact, real terms). The decider
  writes to the owner-words skill, and its measurement is SF-DECIDER-1.

### New items

- **SF-DONE-MEANS-INTAKE-1**: the step at intake that asks the decider and
  stores the answer, under the lock of the job, with the sandbox run.
- **SF-DONE-MEANS-OWNER-1**: the owner chooses or changes the sentences in
  the app when the decider is not sure.
- **SF-DONE-MEANS-ITEM-CHANGE-1**: code that finds an item file that
  changed after intake.
