# SF-REVIEWER-APP-ORDER-1: the owner's steps put the reviewer GitHub App in the trusted sources before any reviewer posts as it

**OPEN.** Filed 2026-12-28 by SF-REVIEWER-SOURCE-MATCH-1. Kind: words and docs.

> **Open board** | Open work | 132 | **SF-REVIEWER-APP-ORDER-1** | **An owner who follows action 11 today replaces the reviewer's source with an App that no reviewer uses, and then no verdict counts** |

## What is wrong

Three texts send the owner to a reviewer GitHub App:

- `docs/owner-actions.md`, action 11, step 29: the build session writes the
  App as the `reviewer` source and as the `securityReviewer` source;
- Your actions of the bootstrap: "Put its login and its GitHub App name in
  both sources";
- the readiness line Reviewer identity: "Make one GitHub App for the reviewer
  and the security reviewer".

No reviewer posts as that App yet (SF-REVIEWER-APP-1). If the App takes the
place of the source that the bootstrap wrote, a Claude cloud reviewer still
posts as the owner through the GitHub App `claude`. Then no verdict counts,
and no job merges. Since SF-REVIEWER-SOURCE-MATCH-1 the readiness line
Reviewer source and Your actions say so, but only after the change.

## What it must prove

- Each of the three texts says when to write the App into the sources: after
  SF-REVIEWER-APP-1, never before. The owner can make the App first.
- A test does the steps of the words in the state of a new install, and the
  record reader still counts a verdict of a Claude cloud reviewer after each
  step.
- When SF-REVIEWER-APP-1 is done, the texts and the rule
  (`Get-SfReviewerSourceMatch`) say that the App matches, with the
  measurement.
