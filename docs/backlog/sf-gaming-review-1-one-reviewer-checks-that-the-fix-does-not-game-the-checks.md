# SF-GAMING-REVIEW-1: no reviewer is asked if a fix games the checks, and the builder and the reviewer can be one model family

**DONE 2026-12-04.** PR: feat/sf-gaming-review-1. Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. The scope freeze lets it through before SF-FLOWS-1 (design section 14.10).

> **Open board** | Closed since this list was last checked | 1 | **SF-GAMING-REVIEW-1** | 2026-12-04. **The reviewer answers if the fix solves the problem or games the checks, and when the settings file turns the check on, the guard refuses a merge without "solves the problem" for the head commit** |

## What is wrong

Design section 3b, The seam. In the source that section names, people at
the seam found a fix that gave the correct output and was not good enough to
keep. The source says that this review stayed necessary. In the factory no
person reads code at the seam (design section 12, decided 2026-12-03). So a
reviewer must answer that question, and its answer must be proof that the
guard reads.

Today the review rules ask if a test could pass with the old code
(`.claude/skills/review-rules/SKILL.md`, Always check 6). They do not ask if
the fix games the checks: a value written for the test's input only, a check
switched off, a result copied from the expected output.
SF-HUMAN-SECURITY-READ-1 says that agents of one model family can share a
blind spot. That item is about one read of the factory's own trust code, and
stays the owner's decision. This item is about every job of a target.

## What to build

- One more question in the review rules that the bootstrap gives each
  target: does the fix solve the problem that the job ticket states (the
  sentences of SF-DONE-MEANS-1), or does it only make the checks pass? The
  rule lists the known shapes.
- The reviewer writes its answer as one fixed line in its report, with a
  fixed set of answers: solves the problem / games the checks. A report
  with no such line has no answer.
- The answer is a record for the exact head commit from the reviewer's
  trusted source (SF-RECORD-WRITE-1 writes the record line that the merge
  proof reads). The merge proof holds it. The guard gets a refusal for: no
  answer, an answer for another commit, the answer "games the checks", and
  Not known.
- Where the registry has a reviewer work type of another model family than
  the builder of the job, routing gives the gaming check to that reviewer.
  Where it has none, the same reviewer answers, and the status comment says
  that the builder and the reviewer are of one model family. That is a
  fact for the owner, not a refusal.

## To decide in the design first

- How the registry says the model family of a work type: a new field, or
  from the product and model fields that exist (a schema change for a new
  field).
- If the gaming check is a question of the one reviewer or a second
  reviewer, when the registry has two families. SF-TOOL-PARITY-1 and
  SF-REVIEW-BAKEOFF-1 say which reviewer choices are proven.

## What it must prove

- The design change in `docs/design.md` sections 5 and 7 first: the new
  proof, the refusals with their rows, and the routing rule.
- The `merge-proof` and `guard-decision` schema changes, and the registry
  change if a field is new, each with a `schemaVersion` bump, a sample, an
  entry in `docs/schema-changes.md` and a contract test.
- A guard test and a mutation for each refusal: no answer line; an answer
  for an older head commit; "games the checks"; an answer from an account
  that is not the trusted source; words outside the fixed set give no
  answer, never "solves the problem".
- A routing test: with two reviewer work types of two model families on,
  the gaming check goes to the family that is not the builder's. With one
  family, the status comment says so. Test data has two jobs with builders
  of two families, so a rule that reads the wrong job fails.
- The bake-off branches (SF-REVIEW-BAKEOFF-1) get one branch with a fix
  that games its test. The reviewer finds it, and the guard refuses the
  merge, in `factory-sandbox`.

## Done (2026-12-04)

**The decisions** (the owner, in the task of this branch):

- The reviewer's report holds one fixed line: `Gaming: solves the problem`
  or `Gaming: games the checks`. No line is no answer. A line the reader
  cannot read is Not known.
- The check is on only when main's settings file sets `gamingCheck` to true.
- No new registry field. Routing to another family is a new item.
- The coordinator chose how the family is read. In review round 1 it
  changed that rule (below): the family comes from the model field, never
  from the product field.

**What was built:**

- `docs/design.md` sections 5 and 7 first: The gaming answer (the line, the
  four refusals, the switch), and The model family (a fact in the status
  comment, not a refusal). The README pictures and their text, the user
  guide's refusal table, the agent guide and the architecture page follow.
- Schemas: `merge-proof` v3 to v4 (the required field `gaming`),
  `guard-decision` v2 to v3 (the check `gaming`), `target-settings` v3 to v4
  (`gamingCheck`, default false). Each has its sample, its entry in
  `docs/schema-changes.md` and its contract test. The job status schema did
  not change.
- The merge proof: the one record reader (`Get-SfJobRecord`) reads the
  Gaming line of a review record only. Two Gaming lines, or reviews on the
  head that give two answers, are Not known.
- The guard: one more refusal step, only when the switch is on. It refuses
  no answer, an answer for another commit, "games the checks", other words,
  and Not known, each with its reason and refusal class. A source that is
  not trusted or that shares an identity is refused like any record.
- The settings reader reads versions 2, 3 and 4, and refuses `gamingCheck`
  in a file of version 2 or 3. The bootstrap moves a file 1 to 2 to 3 to 4,
  and a new file is version 4.
- The reviewer and security reviewer templates ask the gaming question,
  with the known shapes, checked against each sentence of what "done" means.
  Only the reviewer's line is read by the guard.
- Readiness and the merge command say if the check is on or off, and the
  merge command gives the gaming answer for the head commit.
- The model family: `ModelFamily.ps1` gives each work type its family from
  its model field (review round 1). When the builder and the reviewer are
  of one family, the status comment at Review and CI says so as a fact. A
  registry the reader refused gives Not known.

**Tests:** Guard, MergeProof, Settings, Bootstrap, InstallNovice,
FactoryReady, MergeCommand, StepTable, Coordinator, and the new
ModelFamily.Tests.ps1. They hold a kill-resume life with the families in the
step table, two jobs with builders of two families, and two jobs whose
gaming answers are on two head commits.

**Mutation checks:** 36 applied, 36 caught. G1 switch ignored; G2 no line
passes; G3 games passes; G4 old commit passes; G5 other words read as Not
known; G6 an answer that is not a text; G7 found as text true; G8 untrusted
source; G9 shared identity; G10 a found answer with no answer key; S1 v3
with gamingCheck read; S2 switch on with no field; S3 default true; P1 two
lines known; P2 head answers disagree; P3 word case held; P4 answer not
trimmed; P5 an unknown answer written; P6 an older review with two lines
known; P7 gaming not written; B1 no move 3 to 4; B2 move 4 from any version;
B3 new file version 3; B4 a template shape removed; B5 the security
template line removed; R1 readiness always off; C1 merge command always
off; T1 the fact at every state; T2 no length limit; T3 families that
differ said as one; T4 not a document says nothing; T5 an outside word read;
F1 case ignored; F2 both words Claude; F3 builder read from the reviewer;
F4 the coordinator gives no families. S2 and P6 survived the first run;
each got a test (a settings object with no gamingCheck property, and an
older review with two Gaming lines) and was caught on the second run.

**Found on the way:** a `found` value of the text "true" read as true;
the guard now wants a boolean. A backtick escape in an expandable string of
a template test tripped the source hygiene gate; the test now uses a
single-quoted part.

**Left out, each its own item:**

- SF-GAMING-ROUTE-1: the gaming question goes to a reviewer of another
  model family when the registry has one.
- SF-GAMING-SANDBOX-1: a fix that games its test is refused in
  `factory-sandbox` (the bake-off branch of What it must prove).
- Not verified: how real reviewers write the line; SF-GAMING-SANDBOX-1
  measures it.
- Left as is, the design documents it: at CI the family comes from the
  registry of that coordinator run, so a registry change after the review
  changes the sentence.

### Review round 1 (2026-12-04): FIX FIRST

- MUST FIX, `ModelFamily.ps1`: the family came from the product field, and
  stated a family that nothing measured. The `model` field of
  copilot-code-review names Claude and GPT models together, and the Copilot
  CLI entries say "to be measured". Fixed: the family comes from the model
  field. It is known only when every part of the field is one model name of
  one maker (Claude or GPT). Anything else is Not known. GitHub Copilot is a
  product, never a family. The Not known sentence is now "Not known: whether
  the builder and the reviewer are of one model family." `docs/design.md`
  section 7 says the same. ModelFamily.Tests.ps1 and the StepTable cases
  were rewritten to the new rule, with a comment that says why. New cases: a
  Claude Code builder with copilot-code-review gives Not known; two Copilot
  CLI entries give Not known; three jobs with builders of Claude, GPT and
  Not known each get their own sentence.
- NOTE, `New-SfMergeProof.ps1`: a mutation that removed the `^` anchor of
  the Gaming line survived. Fixed with two cases: `Gaming:` only in the
  middle of a finding line is no answer, and a mid-line quote beside a line
  of its own does not make the answer Not known.
- NOTE, the templates said "the third line" while the reader takes the line
  anywhere. Fixed: both templates ask for "one line of its own that starts
  with `Gaming:`", which can be anywhere in the report. Design section 5
  says the same. Two lines still give Not known.
- Left as is, as the coordinator asked: the fact sentence on the reasons of
  a job that waits for the owner at Review and CI, and a SHIP with "games
  the checks", which waits for the owner.
- Mutation checks of round 1: 14 applied, 14 caught. R1A the anchor
  removed; R1B two makers known; R1C a part that is not a model name
  skipped; R1D the Claude name not anchored at its end; R1E case ignored;
  R1F GPT not read; R1G the family from the product; R1H GitHub Copilot as
  a family; R1I the old Not known sentence; R1J no cut at " and "; R1K and
  R1L "the third line" back in each template; T3 and T5 run again on the new
  code. F1 and F2 of the first run checked the product rule, which is gone.
