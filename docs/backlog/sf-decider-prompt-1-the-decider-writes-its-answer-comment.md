# SF-DECIDER-PROMPT-1: no decider writes the answer comment that the coordinator reads

**OPEN.** Filed 2026-12-14 by SF-DECIDER-1. Kind: code and probe.

> **Open board** | Stage 1: pieces | 22 | **SF-DECIDER-PROMPT-1** | **No decider prompt or start script writes the answer comment, so the coordinator has no answer to read** |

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
