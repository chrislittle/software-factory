# SF-DECIDER-SOURCE-1: the decider has no identity of its own, so a target cannot trust any decider answer

**OPEN.** Filed 2026-12-14 by SF-DECIDER-1. Kind: design, code and owner setup.

> **Open board** | Stage 1: pieces | 23 | **SF-DECIDER-SOURCE-1** | **A decider in a cloud scheduled task posts as the owner, like a builder, so the coordinator counts none of its answers** |

## What is wrong

Since SF-DECIDER-1, the coordinator counts a decider answer only from a
trusted source of the kind `decider` whose login no other role can post as
(design section 6). A cloud scheduled task posts as the owner's login with
the GitHub App `claude` (measured, design section 5), and a builder posts
the same way. So a decider in a cloud scheduled task cannot be a trusted
decider source: every answer of it is Not known, and the job waits for the
owner.

The bootstrap writes no decider source (design section 13), and Your
actions says nothing about one.

**The guard does not refuse the decider's login (found in the review of
SF-DECIDER-1).** The decider side refuses a decider source whose login
another role uses (`Get-SfDeciderRefusedLogin`). The guard side does not do
the same: `Get-SfOtherRoleLogin` lists the owners, `github-actions[bot]`
and the coordinator sources, but no decider source. So a reviewer source
that shares the login of the decider source still counts for the guard,
and a decider answer could stand beside a verdict from the same account.

## What it must prove

- Design section 5 first (One identity for each role): the decider's
  identity, for example a decider GitHub App of the owner, and how the
  decider gets its token without a key in a prompt (CLAUDE.md, never handle
  a private key).
- Owner setup in docs/owner-actions.md, click by click, with GitHub's pages
  cited with the date read.
- Your actions says when the settings file has no decider source, and when
  its decider source uses a login that another role uses, in plain words.
- The guard refuses a reviewer, security reviewer, layer-2 scan or test
  record source whose login is the login of a decider source
  (`Get-SfOtherRoleLogin` lists the decider logins), with a test and a
  mutation check for each refusal (hard rule 12).
- In the sandbox: an answer comment from the decider identity counts, and
  the same comment from the owner's account does not.
