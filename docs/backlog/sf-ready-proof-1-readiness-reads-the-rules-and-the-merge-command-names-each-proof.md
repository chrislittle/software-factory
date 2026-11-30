# SF-READY-PROOF-1: the readiness check reads what the branch rules ask, and the merge command names who wrote each proof

**OPEN.** Filed 2026-11-30 from the independent security review (findings SR-01, SR-02 and SR-12). Kind: code.

> **Open board** | Stage 1: pieces | 95 | **SF-READY-PROOF-1** | **The readiness check says Passed for any branch rule, and the merge command does not say who wrote the review** |

## What it is

Three findings of the independent security review:

1. **SR-02, part 1.** `Test-SfFactoryReady` said "Branch protection: Passed"
   when the classic endpoint answered HTTP 200, or when the rulesets endpoint
   listed any one rule. A ruleset that only blocks the deletion of main
   passed.
2. **SR-01, part 2.** Every role posts as the owner's account today. The
   readiness check said nothing about it, and the merge command printed only
   "The guard allowed the merge". The owner, who presses merge, could not see
   who wrote the review.
3. **SR-12.** The merge proof binds the records to the head commit, not the
   job ticket to the pull request. A wrong pair of numbers writes the labels
   of the wrong job. Also, main can move between the guard's read and the
   merge call.

## What it must prove

- Pester cases with answers shaped from GitHub's REST pages: a ruleset that
  only blocks deletion, a pull request without the status check `CI result`,
  and the full set. Only the full set is Passed; the others are Missing and
  name each rule.
- A readiness case: the bootstrap's own trusted sources (the owner's login
  through `claude`) make "Reviewer identity" Missing; a reviewer GitHub App
  that no builder uses makes it Passed.
- Merge command cases: each proof line names the account, the GitHub App and
  the link; a warning line for a shared account and none for an App account.
- Merge command cases: another head branch, and a head repository that is not
  the target, are refused with no write.
- Merge command cases: the merge commit's parent on main is compared with
  `mainHeadCommit`; a failed read is Not known.
- A mutation for each new rule, each caught.
