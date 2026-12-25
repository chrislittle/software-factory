# SF-GUARD-REASON-LENGTH-1: two long reasons of the guard can hide the other reasons from the owner

**OPEN.** Filed 2026-12-25 by SF-CI-RESULT-STEP-1. Kind: code.

> **Open board** | Open work | 150 | **SF-GUARD-REASON-LENGTH-1** | **When the guard cannot read three workflow files with long names, it says so two times, and the owner does not read its other reasons** |

## What it is

The status comment holds 1000 characters. `Get-SfGuardRefusalWords` keeps the
first whole reasons that fit, and stops at the first one that does not fit. It
does not look for a shorter reason after that one.

SF-CI-RESULT-STEP-1 gave a limit to each reason that joins a list of any
length. Two reasons of the guard have no such list, and can still be long:

- **The workflow files on main that the guard cannot read**
  (`Get-SfCiWorkflowUnknownText`). It names three files at most, and each name
  has 100 characters at most. The text then has 587 characters. The guard
  gives it two times: for `CI result`, and for `CI result on main`. The second
  one does not fit. Each reason after it is hidden, and only counted. This was
  run on 2026-12-25: a release stop that was Not known was not in the words.
  The owner does read the first one, and what to do.
- **The version** (`Get-SfVersionFinding`). It puts the item version and the
  version in work into the text. Each must have the form `x.y.z` in digits,
  and nothing limits how many digits.

Options to weigh:

- the second text says only that the cause is the same as for `CI result`;
- the words skip a reason that does not fit, and keep a later one that does;
- a version with too many digits is Not known.

## What it must prove

- A Pester test through the real `Get-SfGuardRefusalWords`: three file names
  of 100 characters on main, and a release stop that is Not known. The owner
  reads the files, what to do, and the release stop.
- A Pester test with a version of 900 digits: the owner reads each other
  reason of the guard.
- A mutation for each new rule.
