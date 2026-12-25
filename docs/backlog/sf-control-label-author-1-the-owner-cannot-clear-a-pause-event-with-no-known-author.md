# SF-CONTROL-LABEL-AUTHOR-1: the owner cannot clear a pause event whose author is Not known

**OPEN.** Filed 2026-12-24 by SF-CONTROL-LABEL-REMOVAL-1. Kind: decision and code.

> **Open board** | Waiting on the owner | 26 | **SF-CONTROL-LABEL-AUTHOR-1** | **If one old event of the pause label has no known author, the pause stays Not known, and the owner cannot clear it with the label** |

## What it is

GitHub gives each label event the field `performed_via_github_app`. If one
event of the pause label or the release stop label does not have it, the
author of that event is Not known. `Get-SfControlLabelState` then gives Not
known for the label, whatever comes after the event. The guard refuses every
merge, and the coordinator starts no worker. The owner sets the label and
removes it, and the answer is still Not known.

Measured 2026-12-24 on the function, with the label off:

| Events, in order | Answer |
|---|---|
| a removal with no field, then a removal by an owner | Not known |
| a removal with no field, then an owner sets the label and removes it | Not known |

No recorded event is without the field (measured 2026-11-29 in
`factory-sandbox`, issues 8 and 17). The shape of an `unlabeled` event is not
measured (SF-OWNER-LABEL-SANDBOX-1). So no target is known that has this
problem.

The step table's words for a Not known pause say that the pause counts only
from a label change by an owner. They do not say that such a change does not
help here.

## The decision for the owner

The change makes a refusal of the guard less strict. So the owner decides.

- **Choice A (recommended).** If the label is off, and its newest event is an
  owner's own removal, the answer is off, whatever came before it. Each other
  case with a Not known author stays Not known. The reason: the owner wait
  has the same rule (design section 4). The owner's removal is the newest
  answer, so no older event can hide a pause that the owner still wants.
- **Choice B.** The answer stays Not known. Then the words for the owner say
  that the label cannot clear it, and what the owner can do: name another
  control issue in the settings file.

## What it must prove

- The owner's choice, in this file and in `docs/design.md` section 4.
- Choice A: each sequence of up to 4 events, as in
  `tests/unit/JobLabelRules.Tests.ps1`, with an owner's own removal after it,
  gives off. A Not known author with no such removal after it is never off. A
  whole guard answer for both labels, and a mutation check of each rule.
- Choice B: a test of the words, and a test that a new control issue with no
  events gives off.
