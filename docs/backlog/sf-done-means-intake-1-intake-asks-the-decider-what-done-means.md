# SF-DONE-MEANS-INTAKE-1: no step asks the decider what "done" means, so every start record says Not known

**DONE 2026-12-25.** PR: feat/sf-done-means-intake-1-ask-what-done-means. Filed 2026-12-04 by SF-DONE-MEANS-1. Kind: code. The owner approved this item in the plan of 2026-12-24, so the scope freeze (design section 14.10) does not hold it.

> **Open board** | Closed since this list was last checked | 1 | **SF-DONE-MEANS-INTAKE-1** | 2026-12-25. **The coordinator stores the decider's sentences of what "done" means before a job goes to Ready, and each worker gets them** |

## What is wrong

Design section 4, What "done" means. SF-DONE-MEANS-1 built the place for the
sentences (the field `doneMeans` of the status comment), the rules for them,
and the start record that gives them to each worker. It did not build the
step that asks the decider. No decider runs yet (SF-DECIDER-1), and no
intake makes a job ticket (SF-INTAKE-1).

So today the field of every job has the answer `none`. Every start record
says `What "done" means: Not known. No decider wrote the sentences.`

## What to build

- At intake, the coordinator asks the decider for the step What "done"
  means (design section 6). The decider answers "written" with two or three
  sentences, or "not sure".
- The answer comes back through GitHub, from the decider's trusted source
  only (SF-DECIDER-1 says how).
- The step gives the answer to `Set-SfStatusDoneMeans`, and writes the
  status comment that it returns. That function stores the first answer
  only.
- If `NeedsOwner` is true, the step adds the label `factory:needs-owner`.
  The function gives `NeedsOwner` true again on a later run for a stored
  "not sure" answer. So a run that stopped between the status write and the
  label adds the label on the next run.
- A job ticket at the state To sort has no status comment today. This step
  writes the first one.
- The step holds the lock of the job while it reads and writes the status
  comment (design section 5). The step table and the merge command copy the
  field from the status comment that they read. A write with no lock can
  come between that read and that write, and the sentences are then lost.
- A job with the answer "not sure" does not go to Ready before the owner
  chooses the sentences (SF-DONE-MEANS-OWNER-1).
- A sentence can hold `@name`. The status comment and each start record show
  the sentence, so GitHub can send a notice to that account. The step
  refuses a sentence with `@`, or writes it so that GitHub sends no notice.
  The security pass of SF-DONE-MEANS-1 found this (2026-12-04).

## What it must prove

- A Pester test: intake with a decider answer "written" writes one status
  comment with exactly the sentences of the decider. A second run writes
  nothing.
- A kill-resume test (CLAUDE.md hard rule 3): stop the step before the
  status write, after it, and after the label. Run it again each time. The
  job ends with one status comment, one answer and, for "not sure", the
  label.
- A Pester test: an answer from an account that is not the decider's
  trusted source is not used.
- A Pester test: a coordinator run for the same job at the same time does
  not write over the sentences. The step waits for the lock, or does
  nothing.
- A Pester test: a failed read of the answer is Not known. The step stores
  nothing, and the job waits (CLAUDE.md hard rule 13).
- A Pester test: a decider sentence with `@name` sends no notice. The step
  refuses it, or writes it in a form that GitHub does not read as a mention.
- A mutation check on each rule.
- One run in `factory-sandbox`: a job ticket shows its sentences, the start
  record of the reviewer holds them, and the review report names them. This
  is the sandbox run that SF-DONE-MEANS-1 left open. (Not done here. It is
  now in SF-DECIDER-SANDBOX-1.)

## Done (2026-12-25)

**What changed.**

- `job-facts-answer` is version 3: the field `doneMeans` holds the answer, the
  sentences and a reason. One question to the decider still gives one answer.
  The prompt asks a fifth question. Version 1 and 2 are refused by number.
- At To sort, the coordinator stores the answer in the status comment through
  `Set-SfStatusDoneMeans`, in the same status write as the job facts. After a
  stop between the labels and that write, the new step `store-done-means`
  writes the status first. The step table refuses Ready without a written
  answer.
- "Not sure" waits for the owner and never goes to Ready by a coordinator
  step. The reason says what the owner can do today: set Ready by hand. The
  workers then get Not known.
- These forms in a sentence are refused: `@`; an issue reference (`#12`,
  `GH-12`, or a path such as `/issues/12`, `/pull/12` or `/discussions/12`
  where the number ends); a link (`://`, `www.` before a name, or the Markdown
  form `](`); a full commit ID of 40 characters; and an HTML character code. A
  short commit ID, a host name with no `www.` and an HTML tag pass
  (SF-DONE-MEANS-MARKUP-1). The answer comment writes each `@` and `#` as its
  JSON escape, so this holds for the reasons too.

**Decided in the design** (section 4, What "done" means, The step at intake).
Two trusted answers that differ only in the sentences agree, and the oldest
sentences count. The first stored answer stays, also a stored not sure. Not
sure is stored only with an eligible intake and one job, so an answer that is
not sure of all does not block a later one. While the sentences are not sure,
the end of the wait does not accept the risk, and the reason names both doubts.
A feature needs no sentences. A status comment that cannot be read is never
written over.

**Tests.** `JobFacts`, `DeciderAnswer`, `DeciderPrompt`, `DoneMeans`,
`StepTable` and `Coordinator` in `tests/unit`. They failed first for the
missing field, parameter and rules. The kill-resume tests stop a run before
each write, with the comment lock and with `-Lock none`.

**Mutation checks.** 40 applied. 39 were caught at first. One survived: a line
of `New-SfDeciderAnswerComment` that emptied the sentences. It was not needed,
because `ConvertTo-SfDoneMeans` drops each bad sentence, and it lost one good
proposed sentence. The line is gone. A new test and a new mutation hold the
rule, and that mutation was caught.

**Not measured.** No model ran with the new prompt, and no sandbox run was
done: SF-DECIDER-SANDBOX-1 holds it. What GitHub does with a mention or a
reference is not verified: its documentation was not reachable on 2026-12-25.
The factory refuses the text, so nothing depends on it.

**Left out, filed:** SF-DONE-MEANS-MARKUP-1 (Markdown or HTML in a sentence).
The owner's choice of the sentences stays in SF-DONE-MEANS-OWNER-1.

**The independent review of 188a5b4d** gave one finding to fix and five notes.

- **The finding: a stored answer had no item.** The answer for item A was stored
  while the job stayed at To sort. Then the title changed to item B. With a
  written answer for A, the job went to Ready with the sentences of A. With not
  sure for A, a good answer for B never counted. The new tests showed both on
  the old code. Now one function (`Get-SfStatusDoneMeansField`) compares the item
  of the status comment with the item ID in the title, exactly. A different or
  missing item gives the answer `none`. The step table, the reader of the job
  facts, the start record, the merge command, the stop, the read wait and the
  count reset all use it. Tests stop a run before each write on both lock hosts.
- **Item change after To sort.** The job does not go back, and the workers get
  Not known. The rest is SF-DONE-MEANS-NEW-ITEM-1.
- **Links.** The rule found only `://`. It now also refuses the forms in the list
  above. Tests hold that file paths and other normal sentences pass.
- **Old descriptions.** The comment in `JobStatusComment.ps1` is correct now. The
  description in the `job-status` schema is not changed: a schema change needs a
  new version, so it is in SF-DONE-MEANS-MARKUP-1.
- **The prompt** says only what the code checks.
- **A feature that becomes one job** at Ready is named in the design, and a test
  holds what its start record says.
- **The review-traps skill** has the new kind of trap. The generated files hold
  only the name and the description of that skill, so they did not change.
- **Found on the way:** SF-RISK-ACCEPT-ITEM-1, the same kind of trap in the
  acceptance of a risk.

**Mutation checks of the fix round.** 28 applied, 28 caught: one for each place
that reads or copies the answer, and one for each part of the new sentence
rules.

**The second review, of 3a010ce4,** gave one finding to fix and three notes.

- **The finding: one failed read of the job ticket deleted the sentences.** In
  the run with no issue, GitHub can fail to give the job ticket. The title is
  then empty. The read wait compared the old item with nothing and wrote
  `none`. The new tests showed it at To sort, Ready and Building, with one and
  with three failed reads, on both lock hosts. Now a title that was not read is
  its own state: the reader's mark of a failed read of the job ticket. The
  write keeps the old item and its answer. The merge command has the same rule
  when it finishes a merged pull request.
- **The other callers.** The reader of the job facts and the start record run
  only at a state from the labels, which come with the title. The count reset
  runs only when no read failed. So their item never comes from a failed read.
- **The sentence rules.** A path refuses only when its number ends there, so a
  file name such as `docs/pull/2026-notes.md` passes. The design names the
  normal forms that stay refused, and the prompt says how to write them.
- **SF-RISK-ACCEPT-ITEM-1** now says what really happens. Its impact is Low.
- **The review-traps skill** has the kind "a compare key comes from a read that
  can fail".

**Mutation checks of the second fix round.** 16 applied, 16 caught: the mark of
a failed read, each place that passes it on, and each part of the end of a path.
