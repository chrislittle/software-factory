# SF-VERDICT-SOURCE-1: a verdict posted by a routine cannot yet be told apart from the owner's own comment

**OPEN.** Filed 2026-11-28 by SF-GUARD-1. Kind: code.

> **Open board** | Stage 1: pieces | 16 | **SF-VERDICT-SOURCE-1** | **A routine posts as the owner's GitHub user, so the account alone cannot prove that the reviewer wrote a SHIP** |

## What it is

The guard (SF-GUARD-1) accepts a review, a security pass or a layer-2 scan
record only when its source kind and its GitHub account match an entry of
`trustedSources` in the merge proof, and its commit is the head commit.

A security pass on another branch measured that routine comments are posted
as the owner's GitHub user, not as a bot. So the account cannot tell the
factory's reviewer from the owner, or from any routine of the owner. The kind
in the proof is only as good as the writer that sets it, and nothing yet sets
it from a fact that a person cannot type.

Find a source that only the reviewer can produce, and make the merge proof
writer (SF-MERGE-PROOF-1) read the kind from it. Options to weigh: a check run
or a commit status that only the factory's GitHub App can write; a record
signed with a key in Key Vault; a reviewer that runs under its own GitHub App
identity. Change `docs/design.md` first.

**The bootstrap writes these sources by default (SF-INSTALL-NOVICE-1).** With
`-Tools claude` or `both`, the bootstrap writes the owner's login with
`performedViaGitHubApp` claude as the coordinator, reviewer and security
reviewer sources (`Get-SfDefaultTrustedSource`). When this item changes the
source of a record, change those bootstrap defaults in the same pull request.
## What it must prove

- A record comment edited after it was written (an old FIX FIRST edited to
  SHIP) does not reach the guard as a record of the head commit. Today the
  merge proof gives Not known for any edited record (SF-MERGE-PROOF-1); the
  chosen source must keep that, or prove the edit cannot happen.
- A comment that says "Verdict: SHIP" for the head commit, written by the
  owner's account outside the reviewer, does not reach the guard as a
  `reviewer` record; a test of the merge proof writer shows it.
- In the sandbox: the reviewer's verdict and an owner comment with the same
  words are both on one pull request, and only the reviewer's counts.
- The security-review skill's "forged signal" check passes on the chosen
  source.