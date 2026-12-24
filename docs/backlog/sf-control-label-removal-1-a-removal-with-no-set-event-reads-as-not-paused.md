# SF-CONTROL-LABEL-REMOVAL-1: another account's removal of the pause label reads as not paused when no event set the label

**OPEN.** Filed 2026-12-24 by SF-OWNER-LABEL-RULE-1 (review round 2). Kind: code.

> **Open board** | Stage 1: pieces | 118 | **SF-CONTROL-LABEL-REMOVAL-1** | **When the events hold a removal of the pause label by another account and no event that set it, the factory reads that it is not paused** |

## What is wrong

`Get-SfControlLabelState` reads the pause and the release stop from the
events of the control issue. It walks the events and holds a removal by
another account against that account only when an earlier event shows that an
owner set the label. If the events hold only the removal, by an account that
is not an owner, the answer is off (`$false`), and the guard and the
coordinator go on. Measured 2026-12-24 on the function with one planted
event.

A removal proves that the label was on. Nobody can say who set it, so the
answer is Not known (CLAUDE.md hard rule 13). It is not verified that GitHub
can give such a list. The review of SF-OWNER-LABEL-RULE-1 found the same gap
in the owner wait, and that item closed it there.

The rule of the pause is not the same as the rule of the owner wait: only an
owner's label counts as a pause. So the fix is not a copy of
`Get-SfOwnerWaitState`.

## What it must prove

- The design first (section 4, The control issue): what a removal with no
  event that set the label means.
- A test of every sequence of up to 4 events with every author, as in
  `tests/unit/JobLabelRules.Tests.ps1`: a removal by an account that is not
  an owner, with no event before it that set the label, is never off.
- An owner's own removal after each of those sequences gives off, so the
  owner always has a way out.
- A mutation check of each new rule.
