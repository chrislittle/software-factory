# SF-LOOPS-DESIGN-1: the design has three loops, a seam with no person, and the owner's role in plain words

**DONE 2026-12-03.** PR: docs/sf-loops-design-1. Filed 2026-12-03 from the owner's decisions of that day. Kind: documents.

> **Open board** | Closed since this list was last checked | 1 | **SF-LOOPS-DESIGN-1** | 2026-12-03. **The design now has the inner loop, the seam, the outer loop and the memory loop, and says the three things the owner decides.** |

## What it is

On 2026-12-03 the owner decided three things from an engineering post by
Anthropic (published 2026-11-25; design section 3b says how it is named).
Design section 12 holds each one with his words:

1. The post is the factory's official source for its structure and its
   terms.
2. The factory starts at the post's end state. No person reads code at the
   seam. The owner says what "done" means when the decider is not sure,
   says yes or no to proposed rules, and answers judgement questions.
3. The outer loop is flexible, and an issue that anybody files on the
   target's GitHub is feedback too.

This item writes those decisions into the design and files the work.

## What it must prove

- `docs/design.md` has a section for the three loops that maps each loop to
  the factory's parts, and sections 4, 5, 6, 9, 12 and 14.10 agree with it.
- The owner-words skill has the loop terms, and the generated Copilot files
  match their sources.
- Each part that is not built has its own OPEN item with a "What it must
  prove" section.
- The Ledger, CopilotInstructions, FactoryWords, NoLiveIdentifiers and
  SourceHygiene tests pass, and the full suite passes.

## Done (2026-12-03)

**What changed.**

- `docs/design.md`, new section 3b, The three loops: the source, why the
  factory has loops, a table of the terms, the inner loop (the builder),
  the seam (the reviewers, CI and the guard), the outer loop (feedback
  sources and one sorting step with four answers), the memory loop, the
  coordinating agent role (the coordinator and the decider, which keep
  their names), the owner's role, and a table of what is built.
- The same file, where the change touches it: the status line; a paragraph
  under "How a job moves"; a fourth picture; section 1 (the owner reads no
  code); section 3 (a pointer); section 4 (the sentences for "done", not
  built); section 6 (two decider steps, not built); section 9 (the feedback
  sources in the settings file, not in the schema yet); section 10 (which
  pieces come in stage 1); section 11 (Your actions); section 12 (four
  rows: the three decisions with the owner's words, and one question that
  is not decided); section 14.10 (three items pass the scope freeze).
- Section 7 used "seam" for another thing in one sentence. It now says
  "place", so the word has one meaning. SF-MODEL-CHOICE-1 got the same
  change.
- `.claude/skills/owner-words/SKILL.md`: the loop terms. It also lists
  fingerprint, feedback source, memory note, proposed rule and judgement
  question, because the new items use them in sentences for the owner.
  `tools/Update-SfCopilotInstructions.ps1` ran and changed no file: the
  generated files hold a skill's name and description, not its text.
- Notes with the date in six items that this design touches, with no change
  to what each must prove: SF-DECIDER-1, SF-INTAKE-1, SF-APP-ACTIONS-1,
  SF-FLOWS-1, SF-HUMAN-SECURITY-READ-1 and SF-TRUST-PATH-APPROVAL-1.

**Items filed.** Stage 1, allowed before SF-FLOWS-1: SF-DONE-MEANS-1,
SF-FAIL-BEFORE-PASS-AFTER-1, SF-GAMING-REVIEW-1. Open work: SF-OUTER-LOOP-1,
SF-MEMORY-LOOP-1, SF-JUDGEMENT-QUESTIONS-1, SF-CHECK-SAYS-WHERE-1,
SF-WEAK-TEST-CHECK-1, SF-ONE-WORKER-PER-KIND-1, SF-LOOPS-SOURCE-LINK-1,
SF-SEAM-WORD-1.

**Existing items checked first.** No item had a judgement question with
choices and a recommendation, so SF-JUDGEMENT-QUESTIONS-1 is new; it builds
on SF-APP-ACTIONS-1, SF-GUARD-WAIT-OWNER-STEP-1, SF-OWNER-LABEL-RULE-1 and
SF-OWNER-LABEL-APP-1. SF-OUTER-LOOP-1 uses SF-WORKER-UNTRUSTED-TEXT-1 and
SF-STRANGER-RUNS-1 for untrusted text. SF-MEMORY-LOOP-1 is the other
direction of SF-APP-PROPOSE-CHANGE-1. SF-GAMING-REVIEW-1 points to
SF-HUMAN-SECURITY-READ-1, which stays the owner's decision.

**Tests and mutations.** None added: this change is documents only, with
no new rule in code. Mutation checks: 0 applied, 0 caught. The Ledger,
CopilotInstructions, FactoryWords, NoLiveIdentifiers and SourceHygiene test
files passed, and the full suite passed after `origin/main` was merged in.

**Found on the way.**

- The address and the title of the post hold a word that the factory words
  gate refuses. Section 3b names the post by publisher, site and dates, and
  SF-LOOPS-SOURCE-LINK-1 holds the choice.
- The post says that review by people at the seam stayed necessary. The
  owner's decision takes people out of the seam. Section 3b says that the
  seam with no person is not proven, and names the four items whose sandbox
  runs are its proof.
- The decider answers from a fixed set (design section 6), and the
  sentences for "done" are free text. Section 6 now says that the sentences
  are text beside the answer written / not sure, and are never proof for
  the guard.
- Three points of the outer loop are not decided, and section 3b lists
  them: how a job ticket that opens again moves through the step table, who
  says yes to a backlog item that feedback made (also a row of section 12),
  and how a feedback issue stays apart from a job ticket.
- `docs/architecture.md` shows what is on `main`, and no loop part is
  built, so it did not change.
