# SF-REVIEWER-START-MATCH-1: the coordinator starts a reviewer whose verdict cannot count

**OPEN.** Filed 2026-12-28 by SF-REVIEWER-SOURCE-MATCH-1. Kind: code and design.

> **Open board** | Open work | 131 | **SF-REVIEWER-START-MATCH-1** | **The coordinator starts the first reviewer of the registry, also when its verdict cannot count and another reviewer that is on matches** |

## What is wrong

`Get-SfStartWorkType` gives the first usable entry of the role in the
registry. It does not read the trusted sources. In the catalogue, the Claude
reviewer on the PC comes before the Claude cloud reviewer. So with both on
and the sources that the bootstrap writes:

- the coordinator writes the start record for the PC reviewer;
- the PC command does not start it, because its verdict would not count;
- the job waits at Review until the time limit of the work type, and then for
  the owner, while a reviewer that matches is on.

SF-REVIEWER-SOURCE-MATCH-1 makes the install's report and the readiness check
say this, and they tell the owner to set the PC reviewer off. The coordinator
itself does not check.

## What it must prove

- The design first: section 5 says what the coordinator does with a reviewer
  whose place does not match its trusted source, and with one that is Not
  known.
- The coordinator reads the answer of `Get-SfReviewerSourceMatch`, not a
  second rule. With one reviewer that matches and one that does not, it
  starts the one that matches, in each order of the registry.
- With no reviewer that matches, it writes no start record. The job waits for
  the owner, and the reason names the reviewer and says why.
- The sentence about the model families (`Get-SfJobModelFamily` and its
  readers) names the reviewer that starts.
- Pester tests, a kill-resume test and a mutation check for each rule.
