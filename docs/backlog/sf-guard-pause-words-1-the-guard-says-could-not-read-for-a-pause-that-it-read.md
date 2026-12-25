# SF-GUARD-PAUSE-WORDS-1: the guard says that it could not read the pause when the read worked

**OPEN.** Filed 2026-12-24 by SF-CONTROL-LABEL-REMOVAL-1 (review). Kind: code.

> **Open board** | Stage 1: pieces | 120 | **SF-GUARD-PAUSE-WORDS-1** | **When the pause or the release stop is Not known, the guard says that it could not read it, also when the read worked, and it does not say what the owner can do** |

## What is wrong

The guard (`Get-SfGuardDecision`) has one sentence for each Not known label
of the control issue:

- "Factory pause: Not known. The guard could not read if the factory is
  paused."
- "Release stop: Not known. The guard could not read if merging stopped for a
  release."

The answer is also Not known when the read worked, and the events do not show
that an owner made the change (design section 4, The control issue). Then the
sentence is false, and the owner looks for a failed read. The sentence also
gives no way out. In most of these cases the owner sets the label and removes
it. With an event that has a Not known author, that does not help
(SF-CONTROL-LABEL-AUTHOR-1).

The app has an action for the pause only. For the release stop, the owner
changes the label on the GitHub page of the control issue.

The guard cannot tell the causes apart, because the merge proof carries only
true, false or null for each label (`factoryPaused`,
`mergingStoppedForRelease`). So the proof must carry the cause. That is a
change of the merge proof schema.

The step table has the same gap (`Get-SfNextStep.ps1`): "The pause counts only
from a label change by an owner". It does not say what the owner can do.

## What it must prove

- The design first (section 4, The control issue): the causes of a Not known
  answer, and the words and the way out of each one.
- The merge proof schema goes up one version, with an entry in
  `docs/schema-changes.md`. The guard refuses each cause, and an unknown cause,
  as Not known. No cause makes the guard less strict.
- Whole guard answers for both labels: a failed read, no control issue, a
  change that no owner made, and an event with a Not known author. Each has
  its own true sentence, and no sentence gives a way out that does not work.
- The step table's words follow the same causes.
- A mutation check of each rule.
