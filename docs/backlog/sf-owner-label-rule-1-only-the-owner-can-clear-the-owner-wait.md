# SF-OWNER-LABEL-RULE-1: any account with write access can remove "Waits for the owner", reset the round or change the work type

**OPEN.** Filed 2026-11-29 by SF-SECURITY-REVIEW-1 (finding SR-13). Kind: design and code.

> **Open board** | Stage 1: pieces | 98 | **SF-OWNER-LABEL-RULE-1** | **A worker can remove the owner's wait label or reset the round label, because the factory reads them as plain labels** |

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
