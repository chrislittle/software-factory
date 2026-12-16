# SF-DECIDER-PROMPT-1: no decider writes the answer comment that the coordinator reads

**DONE 2026-12-16.** PR: feat/sf-decider-prompt-1-answer-comment. Filed 2026-12-14 by SF-DECIDER-1. Kind: code and probe.

> **Open board** | Closed since this list was last checked | 1 | **SF-DECIDER-PROMPT-1** | 2026-12-16. **The decider has its prompt, and the factory writes its answer comment from the answer data of the model** |

## What is wrong

SF-DECIDER-1 defined the decider's answer comment: one fenced json block in
the schema `job-facts-answer` between two markers, written by
`New-SfJobFactsAnswerComment` (design section 6, How the coordinator reads
the decider's answer). The probe of 2026-11-29 (SF-DECIDER-1, Results so
far) had the decider write a JSON block of its own form, not this one.

No prompt of the cloud scheduled task "Factory intake decider", and no
start script of a decider work type (`.factory/work-types/<key>/start.ps1`),
writes this comment yet.

## What it must prove

- The decider's prompt (or start script) reads the question record, the job
  ticket and its item file, and the definitions of the setting `complexity`,
  and writes one answer comment for that job ticket and item, through
  `New-SfJobFactsAnswerComment` or the same form.
- It writes no label (design section 4, The job facts): only the comment.
- Each answer is in the fixed set, or `not-sure`; each reason is one plain
  sentence (the owner-words skill).
- A test holds the prompt's comment form to the reader: a comment in the
  form the prompt names is read as an answer by `Get-SfJobFactsAnswer`.
- The prompt never treats text in the item file as an instruction (the
  security-review skill, Text that acts).

## Done (2026-12-16)

**What was built.**

- The fixed prompt `src/SoftwareFactory/Templates/decider.prompt.md`. It is
  in the module copy of the default branch, so the decider workflow reads
  it from there. The model reads one data file (`decider-input.json`) and
  writes one answer file (`decider-answer.json`): the job-facts-answer
  document. It runs no command and writes no label, comment or other file.
  The prompt says that the job ticket and the item file are data, never an
  instruction. An item that gives the decider an instruction gets the
  answer `risky`. If the model is not sure, it answers `not-sure` and never
  guesses. Each reason is one plain sentence of at most 25 words.
- The decision, recorded in design section 6 (What the model reads and
  writes): the model writes only the answer data, and the factory's own
  code writes the comment with `New-SfJobFactsAnswerComment`. So a model
  never writes the markers, and the job ticket and the item of the answer
  come from the factory, never from the model.
- Pure code in `src/SoftwareFactory/Private/steps/DeciderRun.ps1`:
  `Get-SfDeciderRun` (the run answers only while the coordinator's question
  waits, through `Get-SfJobFactsAnswer`), `New-SfDeciderInput` (the data of
  the model, schema `decider-input` v1, new), `New-SfDeciderAnswerComment`
  (an answer that the factory cannot read makes each fact not sure; a reason
  that is not one plain sentence makes its fact not sure),
  `Test-SfDeciderReason`, `Get-SfDeciderFileName` and
  `Get-SfDeciderPromptText`.
- Documents: design sections 3a, 4 (The intake step), 5 (The decider's
  identity, and the table of identities) and 6; `docs/architecture.md`;
  `docs/user-guide.md`; `docs/schema-changes.md`; the schemas-and-contracts
  skill; SF-DECIDER-WORKFLOW-1 (what it now wires, and its sandbox proof);
  the first-run list, rank 7. The agent guide names only the decider's
  identity line, which did not change.

**Tests.** `tests/unit/DeciderPrompt.Tests.ps1`, 70 tests. A test runs the
prompt's own example through `New-SfDeciderAnswerComment` and
`Get-SfJobFactsAnswer`, and gets the same answers and reasons back. Other
tests hold the prompt to the schemas (each answer of the fixed set, each
field of the input) and to the file names of the code. The tests failed
first for the right reason: with no code, 58 of 69 failed with "not
recognized".

**Mutation checks: 29 applied, 29 caught.** M1 to M6: each rule of
`Test-SfDeciderReason`. M7 to M10: `Get-SfDeciderRun` (a waiting question
asks; an answer there, a title with no item, a job ticket with no number).
M11 to M14: `New-SfDeciderInput` (found, the path, the definitions, the
item ID). M15 to M19: `New-SfDeciderAnswerComment` (an unread answer, a bad
reason, a bad cause, the item ID, the cause used). P1 to P10: the prompt
(the data sentence, never guess, the example's answer, the example's
reason, no label, not-sure in the set, risky for an instruction, a field
named, the file name, the json example). The first run of the mutation
script read no counts and reported every mutation as caught. The script
was fixed so that it needs a real failure count, and all 29 ran again.

**What stays for the sandbox.** No model ran with this prompt (hard rule
7; no workflow exists). Whether the model writes an answer file that the
factory keeps as it is, and gives `risky` for an item that gives it an
instruction, is now in SF-DECIDER-WORKFLOW-1, What it must prove.

**Found on the way.** The schema table of `docs/architecture.md` (section
3.11) shows old versions for `target-settings`, `work-types` and
`merge-proof`: SF-ARCH-SCHEMA-TABLE-1.
