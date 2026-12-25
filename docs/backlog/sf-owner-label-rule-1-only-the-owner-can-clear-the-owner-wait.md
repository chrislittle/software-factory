# SF-OWNER-LABEL-RULE-1: any account with write access can remove "Waits for the owner", reset the round or change the work type

**DONE 2026-12-24.** PR: fix/sf-owner-label-rule-1-only-the-owner-clears-the-wait. Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-13). Kind: design and code.

> **Open board** | Closed since this list was last checked | 1 | **SF-OWNER-LABEL-RULE-1** | 2026-12-24. **Only an owner's own label event clears the wait for the owner, lowers the round or replaces the work type** |

## What it is

The guard reads `factory:needs-owner` as a label, with no rule for who set
or removed it (`src/SoftwareFactory/Private/guard/Get-SfGuardDecision.ps1`,
check 6). The step table reads the round and the work type from the labels
of the job ticket, also with no such rule
(`Get-SfJobLabelState`). Every worker today writes with the owner's account
(review, SR-01). So a worker can:

- remove `factory:needs-owner`, and the job no longer waits for the owner;
- set `round:1` again, and get three more rounds;
- change the `worker:` label.

The guard still needs every other proof, so this alone merges nothing. But
it removes the wait for the owner that hard rule 13 depends on.

The pause already counts only from an owner's own label event, not through
a GitHub App (`src/SoftwareFactory/Private/mergeproof/MergeProofOwnerFields.ps1`).
The review (`docs/reviews/2026-11-30-security-and-engineering-review.md`,
SR-13) asks for the same rule where these labels gate something: the
removal of `factory:needs-owner` counts only from an owner's own label
event. Use the pause's reader; do not build a second one.

**One removal is not an owner's** (added 2026-12-24 by SF-READ-WAIT-TIME-1).
The coordinator removes `factory:needs-owner` itself when failed reads caused
the wait and all reads work again (design section 14.1). It does so only when
the issue events show that it set that label itself. A rule that counts only
an owner's removal must let this one count, or such a job waits for ever.

**One gap that this item closes** (design section 14.1, gap 3). A worker can
have the login and the GitHub App of the coordinator source. At To sort, it can
remove a label that a stop set with no status write. If a run then writes the
status with no wait for the owner, the events look like a read wait that
ended, and the coordinator asks the decider one time. The rule here must tell
the coordinator's own removal from that worker's.

## What it must prove

- The design change in `docs/design.md` first: which label events count
  from whom, for the owner wait, the round and the work type.
- Guard and step table tests: a removal of `factory:needs-owner` by a
  worker's account, or through a GitHub App, still waits for the owner; a
  removal by an owner does not; a failed read of the events is Not known.
- A mutation check of each new rule.

## Done (2026-12-24)

**The rules** are in `docs/design.md` section 4, The labels of a job ticket
that gate a step. In short:

- Any account can set the owner wait. Only an owner's own event clears it. A
  GitHub App with the owner's login is not the owner.
- The coordinator can set the same round or the next one, and a work type
  when there is none. Only an owner can lower the round, or replace or remove
  the work type.
- The coordinator is the source of the kind `coordinator` in
  `trustedSources` of the settings file.

**What changed.**

- `Get-SfLabelEventList` (`MergeProofOwnerFields.ps1`) is now the one parser
  of label events. The pause's reader (`Get-SfControlLabelState`) and the
  reader of the owner's answer to a stop (`Get-SfOwnerLabelRemovedTime`) use
  it too. Each had its own walk of the events. The second one did not check
  the id of an event, which its help said it did.
- `JobLabelRules.ps1` holds the rules. The step table reads them as
  `labelRules` at To sort, Ready, Building, Review and CI, before every step.
  The To sort branch itself did not change.
- After a removal that does not count, the coordinator sets the label again.
  The status comment says so, and keeps the reason it had.
- The guard reads the field `ownerWait` of merge proof version 7. The guard
  does not read the round or the work type: neither is a proof of a merge.
- The job read makes one more GitHub read at those five states, and the merge
  proof one more. A job that shows its wait makes none.

**Merge order.** SF-CI-CONTINUE-ON-ERROR-1 merged first. It moved the merge
proof from version 5 to 6. This branch has it merged in, and moves
the proof from version 6 to 7. A version 7 proof has both new fields,
`continueOnError` and `ownerWait`. The tests take away each one in turn.

**Meeting point with SF-READ-WAIT-TIME-1** (branch
`fix/sf-read-wait-time-1-a-short-fault-clears-itself`). There the coordinator
itself removes `factory:needs-owner` when a wait for failed reads ends. This
rule does not count that removal: `ownerWait` is true, and the next run sets
the label again. So with both on `main`, a wait for failed reads does not end
by itself. The branch that merges second joins the two, with a test of a whole
run. A join that lets the coordinator's removal give `ownerWait` false loosens
a refusal of the guard. It needs its own rule in the design and the owner's
branch scan.

**Limits.** A worker on the owner's PC writes as the owner, and GitHub gives
nothing that tells them apart (SF-WORKER-ADMIN-TOKEN-1). With a cloud
scheduled task as the coordinator, a cloud worker has the same identity: it
can raise the round by one, or set the work type before routing
(SF-COORDINATOR-SOURCE-1). It cannot clear the owner wait, if its label
events carry its GitHub App. That is not verified: with no App on them, it
can (SF-OWNER-LABEL-SANDBOX-1). On the GitHub
Actions host each workflow of the target has the coordinator's identity
(SF-ACTIONS-HOST-IDENTITY-1).

**Tests.** New: `tests/unit/JobLabelRules.Tests.ps1` (189 tests of the parser,
the rules and the step table, after review round 4). `tests/unit/Coordinator.Tests.ps1` has a new
part with whole runs on a model of GitHub: a removed wait, a reset round, a
changed work type, the owner's repair of each, a failed read, a late event,
the coordinator's own work type write, and a run stopped before each write.
New cases are in JobReader, MergeProof, Guard and the guard attack list.
Tests changed on purpose: three coordinator tests that said the run reads no
issue events, and four merge proof tests of a failed read, which now also
give a null `ownerWait`.

**Mutation checks.** 63 applied, 63 caught. The first pass caught 60. The three
that survived showed three missing tests (a run's own label must not hide
another account's change; the job read must read the events when the status
shows a wait and the label is gone; an event with no App field after a pause
is Not known). The tests were added, and each mutation is now caught.

**Found by the full suite.** The gate that keeps the merge call out of the
coordinator (`CoordinatorNoMerge.Tests.ps1`) refused five code forms in the
new and changed functions. The code was written again in the forms that the
gate allows. The gate and its allow-list did not change. The 20 mutations of
the rewritten functions were run again, and each was caught.

**Review round 1** (commit b88909d, FIX FIRST). Every finding was correct.

1. The design said as a fact that a label event of a cloud scheduled task
   carries the App `claude`. Only comments are measured. The design now says
   that this and the shape of an `unlabeled` event are not verified, and what
   happens in each case. Both are in SF-OWNER-LABEL-SANDBOX-1, with the
   proof. The reader's help and the user guide said the same: corrected.
2. The kept reason grew by one sentence about the model family at each
   removal at Review and at CI: the reason that was read back held the
   sentence, and the writer added it again. `Get-SfReasonWithoutModelFamily`
   now takes it off first, also when the family changed between two runs. The
   writer adds no other words to a reason. The new tests read the written
   status document over three removals, and over two at each state with no
   family. Twelve of them failed before the fix.
3. `docs/architecture.md` said `merge-proof` v5 in the text and 4 in its
   table: both said 6 then. The design's sentence about version 5 names the
   version that began it. SF-ARCH-SCHEMA-TABLE-1 names the corrected row.
4. The design says that a job whose wait another account removed before this
   rule waits again one time.
5. The trap is in the review-traps skill.

Mutations of the round: 9 applied, 9 caught (5 new, and 4 run again on the
changed function).

**Review round 2** (commit 45d6391, FIX FIRST). Every finding was correct.

1. The owner wait: a removal by another account gave "does not wait" when no
   event showed that the label was on. Now the newest event gives the answer.
   A removal by a known account that is not an owner always waits, and one by
   a Not known author is always Not known. An owner's own removal always
   clears the wait.
2. The round and the work type: the removal of a label that a Not known
   author set was a pass. So was a removal of a label that no event set. Both
   are Not known.
3. A normal round change of the coordinator read as a change of another
   account when GitHub listed the removal and not yet the new label. It is
   Not known, and no problem for the run that wrote the label. A removal by
   another account is still a violation.
4. A run that stops between two label removals was on main before this
   branch: filed as SF-LABEL-REPAIR-PARTIAL-1.

The rule for the round and the work type is now a state machine that accepts
only sequences that fit together. New tests build every sequence of up to 4
events for the owner wait, and of up to 3 events with two labels for the
round and for the work type, with each author. They hold each answer to the
design: 4681 sequences, and 17476 cases for each kind. They found more than
the review did:

- another account set the label of a Not known author again, and that hid the
  Not known author;
- the coordinator set a label while an earlier Not known event was open;
- the coordinator set an older round again, and it did not count as the
  newest;
- a label that the events show as on was gone with no event, and that was a
  pass. The design already said Not known. An older round is the exception;
- an owner removed one other label, and the newest round of the owner was
  then not the one that counted.

One time, sequences of 4 events were run too (279620 cases for each kind),
with no error. They take 5 minutes, so they are not in the suite.

The same kind of gap is in the pause's reader on main. It is filed as
SF-CONTROL-LABEL-REMOVAL-1.

Mutations of the round: 50 applied, 50 caught. The first pass left nine
survivors. Eight were missing tests. One was a better rule than the code: a
label that the run wrote and that is gone is Not known.

**Review round 3** (commit 4870e9f, FIX FIRST). The finding was correct.

1. The owner could follow the words and still not clear a wait. A label that
   the events show as on, and that left the job ticket with no event, was Not
   known in every run. Now an owner's labeled event settles each older label
   of the kind that is gone. A label still on the job ticket is judged as
   before, and so is a change after the owner's event.
2. The test of the way out made the owner remove labels that were not on the
   job ticket. Now each step comes only from the labels on the job ticket.
   It runs for every sequence of up to 3 events and each set of labels, and
   with one removal by the owner not listed for sequences of up to 2. For the
   round, the next round of the coordinator must then count too.
3. A round of the coordinator that does not follow, after its own removal of
   the last round, is now Not known. It was a change that does not count.
4. The words for each stop were followed step by step. The user guide now
   says to close the list of labels between the removal and the addition, to
   add a label also when there is none, and which round is correct before the
   first builder.
5. The trap is in the review-traps skill.

Mutations of the round: 61 applied, 61 caught (all mutations of the
changed file, the new rules included). The first pass left two survivors of
62. One was a missing test: the owner adds the correct type first and then
removes another one. One was a condition that changed nothing: the code no
longer has it.

After the merge of SF-CI-CONTINUE-ON-ERROR-1, 8 mutations of merge proof
version 7 were applied and 8 were caught: the version in the guard (2), in
the schema (1) and in the writer (1), each new field as a necessary field of
the schema (2), and the two answers of the guard about the owner wait (2).

**Meeting point with SF-DECIDER-FIRE-1** (merged from `main` in this round).
At To sort, a wait that another account removed now gets the words of this
rule and keeps the old reason; before, the decider's rule wrote its own words.
In both, the job waits and nothing is asked. The decider's rule still holds
when no event of the label is listed. Four of its tests changed: the words in
two, and the model of GitHub in the other two, because the model now makes
an event for each label write.

**Review round 4** (commit 52039a75, FIX FIRST), and the meeting point with
SF-LABEL-REPAIR-PARTIAL-1, which `main` got first.

1. The design gave version 6 beside `ownerWait` in one place. It is 7 now. A
   search of all documents found no other. The trap is in the review-traps
   skill.
2. The review noted one sequence: the owner sets round 2, the coordinator
   removes it, and another account and then the coordinator set round 1. It
   is Not known now, and it was a refused change. It stays so: a rule for it
   would also refuse a round 3 of the coordinator whose event is late. The
   job stops in both cases.
3. The repair of a stopped label change read names only, and it ran before
   the label rules. It removed the old round when another account had set the
   new one, and it could remove a round that an owner had set last. Now the
   label rules come first (`Get-SfTrustedLabelRepair`; `docs/design.md`
   section 5, The label repair). The reader also reads the events when the
   repair would remove a round label.
4. With two round labels, the status comment kept its old reason, so the
   owner did not get the words of this rule. Now it gets them.

What the tests found right, with no change: a stop after each call of Review
to Building and of CI to Building, with the coordinator's own events, also
listed late, ends in the correct state. The job never waits for the owner. The
labels of an older stop are repaired. The repair keeps the wait, and only an
owner's own removal clears it.

The tests are in `tests/unit/Coordinator.Tests.ps1` (the repair and the label
rules agree), `JobLabelRules.Tests.ps1` and `JobReader.Tests.ps1`. Twelve
failed before the change. Mutations of the round: 12 applied, 12 caught.

**Review of round 4** (commit 52e53c86): SHIP, 0 to fix. The reviewer ran
about 600 jobs with a stop before each write and with late or missing events.
Each ended in the correct state, or waited for the owner. The design now
states the cases in which the repair acts while the label rules are Not
known. The new trap kind is in the review-traps skill.

**Left, each as its own item.** SF-OWNER-LABEL-SANDBOX-1 (no sandbox run was
made; the author of a label event of each host is not measured),
SF-STATE-LABEL-RULE-1 (the state and risk labels are still plain labels),
SF-APP-OWNER-WAIT-EVENTS-1 (the app reads the wait from the label only),
SF-CONTROL-LABEL-REMOVAL-1 (review round 2) and SF-WAIT-REASON-NO-ROUND-1
(round 4). SF-LABEL-REPAIR-PARTIAL-1 (review round 2) is done on `main`.
