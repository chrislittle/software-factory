# SF-ORDINAL-COMPARE-2: a word with a character that nobody sees counts as the exact word

**OPEN.** Filed 2026-12-24 by SF-CI-CONTINUE-ON-ERROR-1 (review round 1). Kind: code.

> **Open board** | Stage 1: pieces | 27 | **SF-ORDINAL-COMPARE-2** | **The guard's exact comparisons do not see some hidden characters, so a word that only looks like SHIP or success counts as it** |

## What it is

PowerShell compares two texts by culture rules, also with `-ceq`. Those rules
ignore some characters, for example U+200B and U+00AD. Measured on 2026-12-24
with PowerShell 7.5.4 on Linux, for `success` with U+200B after it:

| Comparison | Answer |
|---|---|
| `-ceq 'success'`, `-cin @('success')`, `-ccontains 'success'` | True |
| `switch -CaseSensitive` with the case `'success'` | the case runs |
| `''` compared with a text of only U+200B by `-eq` | True |
| `'#a'.StartsWith('#')` with U+200B before the `#` | True |
| `-cmatch '^success\z'` | False |
| `ContainsKey` of a hashtable | False |

SF-CI-CONTINUE-ON-ERROR-1 fixed its own comparisons. These older ones read
text that comes from outside the factory:

- **The guard,** `Get-SfGuardDecision.ps1`: the merge base and main's head
  commit, the item version and the version in work, the names of the proof's
  fields.
- **The guard,** `GuardHelpers.ps1`: `commit`, `workflowPath`, `status` and
  `conclusion` of each run; `kind`, `login` and `performedViaGitHubApp` of a
  record's source; the verdict; the commit and the base commit of a record;
  the gaming answer.
- **The merge proof,** `New-SfMergeProof.ps1`: `head_sha` and `name` of a job,
  the job name `CI result`, the commit of a record, the base branch.
- **The merge proof,** `RecordComment.ps1`: the word after `Verdict:` and the
  answer after `Gaming:`.
- **The merge proof,** `MergeProofOwnerFields.ps1`: the item file's path, the
  file name and status of a changed file, the owner's login of an event.
- **The workflow reader,** `CiWorkflow.ps1`: the ids in `needs`, and
  `StartsWith('#')` for a comment line.

SF-ORDINAL-COMPARE-1 is the same defect in the bootstrap's compares of a whole
file. This item is the guard, the merge proof and the workflow reader.

No attack is proven. A commit id, a status, a conclusion and a login come from
GitHub, and a commit id is checked for its shape first. The file names, the
workflow text and the text of a comment can hold such a character.

Look at the settings reader and the step table for the same comparisons.
Decide on one helper for an exact comparison, and a test that finds the
operators in `Private/guard/` and `Private/mergeproof/`.

## What it must prove

- A guard test for each field above: the passing word with U+200B in it, and
  with U+00AD in it, is refused or Not known.
- A test fails when a new `-ceq`, `-cne`, `-cin`, `-cnotin`, `-ccontains` or
  `-cnotcontains` compares outside text in the guard or the merge proof.
- A mutation check of each changed comparison (CLAUDE.md hard rule 12).
