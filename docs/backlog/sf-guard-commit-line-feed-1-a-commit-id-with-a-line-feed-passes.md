# SF-GUARD-COMMIT-LINE-FEED-1: the guard takes a commit id with a line feed at its end

**OPEN.** Filed 2026-12-24 by SF-GUARD-ATTACK-TESTS-RAW-1. Kind: code.

> **Open board** | Stage 1: pieces | 32 | **SF-GUARD-COMMIT-LINE-FEED-1** | **A commit id with a line feed at its end passes as a full commit id, and the guard allows the proof** |

## What it is

`Test-SfCommitId` matches a commit id with `^[0-9a-f]{40}$`. In .NET, `$`
also matches before a line feed at the end of the text. So a commit id of 40
characters and one line feed passes.

Measured 2026-12-24 (PowerShell 7.5.4): a passing merge proof whose head
commit has a line feed at its end, in every place, got `allow` from
`Test-SfMergeAllowed`. The decision carried the commit id with the line
feed, and `Test-Json` said that it matches
`schemas/guard-decision.schema.json`, which has the same pattern.

The guard uses the same form of pattern for a version (`Get-SfVersionFinding`)
and for a job id (`Get-SfCiResultJobFinding`). Measured the same day: each
takes a line feed at the end as readable. The item version `1.1.2` with a line
feed, and the job id `build` with a line feed in `missingNeeds`, were each
refused. But the outcome was `refused`, not Not known, and the line feed was
in the sentence that the owner reads. Those two patterns are there to keep
such text out of a sentence.

**What it can do today.** Every commit id in the proof must be the same text,
so a line feed in one place is refused. No writer of the factory adds one.
What GitHub answers to a merge call with such a commit id is not verified.

## What it must prove

- `Test-SfMergeAllowed` refuses a proof whose head commit has a line feed at
  its end, with the check `proof`. It is a case in
  `tests/fixtures/guard-attacks/attacks.json`.
- A version and a job id with a line feed at the end are Not known.
- The other places in `src/SoftwareFactory` that match a commit id are
  checked, and the item says the result for each.
- Mutation checks: each pattern is put back, and a test fails.
- A change to a refusal of the guard needs the owner's branch scan (AGENTS.md
  section 5).
