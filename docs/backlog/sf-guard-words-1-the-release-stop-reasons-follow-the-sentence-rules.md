# SF-GUARD-WORDS-1: five reasons of the guard follow the sentence rules

**OPEN.** Filed 2026-12-24 by SF-APP-WORDS-1. Kind: code.

> **Open board** | Open work | 147 | **SF-GUARD-WORDS-1** | **Five reasons of the guard break a sentence rule, and their words change only with the owner's scan** |

## What it is

`src/SoftwareFactory/Private/guard/Get-SfGuardDecision.ps1` gives two reasons
for the check releaseStop that break the -ing rule of the owner-words skill:

- "Merging stopped for a release. It starts again after the Release press."
- "Release stop: Not known. The guard could not read if merging stopped for a
  release."

A branch that changes a refusal of the guard needs the owner's branch scan
(AGENTS.md section 5). So SF-APP-WORDS-1 left both texts as they are, and
`exactTexts` in `tests/fixtures/sentence-rules.json` names them. The words to
use: "Merges stopped for a release. They start again after the Release press."
and "The guard could not read if the merges stopped for a release."

SF-CI-RESULT-STEP-1 brought three more to `GuardHelpers.ps1` (2026-12-25). Each
has a sentence that is too long. The pull request of that item says that the owner's scan read commit 39d61a29.
That commit holds these exact words, so `exactTexts` names them too. The words
to use:

- "Write each one in a form that the factory reads. The section The CI result
  job of the factory's docs/agent-guide.md shows these forms."
- "Write it in plain YAML, with one job named CI result. Put its name on one
  line, not as a block text. Put each quoted value on one line. Use no tag and
  no tab, and no alias in that job. Use no key or job id two times."
- "The if: of the CI result job on the head commit is not exactly always().
  GitHub can then skip the job when a job that it needs fails."

These sentences are longer in total. Measure each reason against the limits of
the status comment (SF-GUARD-REASON-LENGTH-1).

## What it must prove

- The five reasons have the new words, and the same cases give them.
- `exactTexts` is empty, and the module's gate passes.
- Nothing recognises one of the reasons by its old text, also not a text that a
  status comment on GitHub already holds.
- The user guide and the tests that quote a reason follow it.
- The owner ran the branch scan.
