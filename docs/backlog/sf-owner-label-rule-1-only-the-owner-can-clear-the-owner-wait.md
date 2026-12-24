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
- The guard reads the field `ownerWait` of merge proof version 6. The guard
  does not read the round or the work type: neither is a proof of a merge.
- The job read makes one more GitHub read at those five states, and the merge
  proof one more. A job that shows its wait makes none.

**Merge order.** Another branch (SF-CI-CONTINUE-ON-ERROR-1) also moves the
merge proof from version 5 to 6. The branch that merges second must take
version 7: the schema, the writer, the guard, the samples, the attack list
(its passing proof, and each whole proof held as text),
the tests and the entry in `docs/schema-changes.md`.

**Limits.** A worker on the owner's PC writes as the owner, and GitHub gives
nothing that tells them apart (SF-WORKER-ADMIN-TOKEN-1). With a cloud
scheduled task as the coordinator, a cloud worker has the same identity: it
can raise the round by one, or set the work type before routing
(SF-COORDINATOR-SOURCE-1). It cannot clear the owner wait, if its label
events carry its GitHub App. That is not verified: with no App on them, it
can (SF-OWNER-LABEL-SANDBOX-1). On the GitHub
Actions host each workflow of the target has the coordinator's identity
(SF-ACTIONS-HOST-IDENTITY-1).

**Tests.** New: `tests/unit/JobLabelRules.Tests.ps1` (110 tests of the parser,
the rules and the step table). `tests/unit/Coordinator.Tests.ps1` has a new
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
   table: both say 6 now. The design's sentence about version 5 names the
   version that began it. SF-ARCH-SCHEMA-TABLE-1 names the corrected row.
4. The design says that a job whose wait another account removed before this
   rule waits again one time.
5. The trap is in the review-traps skill.

Mutations of the round: 9 applied, 9 caught (5 new, and 4 run again on the
changed function).

**Left, each as its own item.** SF-OWNER-LABEL-SANDBOX-1 (no sandbox run was
made; the author of a label event of each host is not measured),
SF-STATE-LABEL-RULE-1 (the state and risk labels are still plain labels) and
SF-APP-OWNER-WAIT-EVENTS-1 (the app reads the wait from the label only).
