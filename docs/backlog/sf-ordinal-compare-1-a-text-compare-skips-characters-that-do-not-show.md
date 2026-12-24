# SF-ORDINAL-COMPARE-1: a text compare skips characters that do not show, so two different texts count as the same

**OPEN.** Filed 2026-12-24 by SF-BOOTSTRAP-VOUCH-2. Kind: code.

> **Open board** | Open work | 30 | **SF-ORDINAL-COMPARE-1** | **A compare of two texts skips characters that do not show, so a changed file can count as the factory's own** |

## What is wrong

`-ceq` and `-cne` in PowerShell compare by the rules of a language, not
character by character. They skip some characters that do not show. Measured
2026-12-24 with PowerShell 7.5.4 on Linux: `ab` with a zero-width joiner, an
escape, a null character or a direction mark between the two letters is equal
to `ab` for `-ceq` and for `-ccontains`. Pester's `Should -BeExactly` also
passes for such a text.

SF-BOOTSTRAP-VOUCH-2 found this in the check of the bootstrap's own pull
request, and changed that compare. The same compare of a whole file text is
still in four places that say whether a file of the target is the factory's:

- `Private/bootstrap/WorkTypeScriptPlan.ps1` (the scripts of a work type);
- `Private/bootstrap/CopilotStartWorkflow.ps1`;
- `Private/bootstrap/MergeWorkflowFile.ps1`;
- `Private/bootstrap/ActionsHostFiles.ps1` (the coordinator workflow).

A file with such a character counts there as unchanged, and Your actions does
not name it. The rest of the module compares logins, labels, commands and
first lines with `-ceq` too. Which of those take text from GitHub, and what a
skipped character changes there, is not traced yet.

## What it must prove

- The four compares above are character by character
  (`[string]::Equals` with `Ordinal`), each with a test that adds one
  zero-width character.
- Each compare in the guard, the verdict readers and the coordinator that
  takes text from GitHub is listed, with a test for each one that changes.
- A mutation check: with `-ceq` back, the test fails.
