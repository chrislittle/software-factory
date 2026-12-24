# SF-GUARD-DUPLICATE-NAME-1: the guard allows a proof with a field name two times when the text is loose JSON

**OPEN.** Filed 2026-12-24 by SF-GUARD-ATTACK-TESTS-RAW-1. Kind: code, security.

> **Open board** | Stage 1: pieces | 30 | **SF-GUARD-DUPLICATE-NAME-1** | **A comment or an extra comma in the text of a merge proof turns off the refusal of a field name given two times** |

## What it is

The guard refuses a merge proof with one field name two times in one object.
`Test-SfJsonDuplicateName` finds the name. It reads the text with
`System.Text.Json.JsonDocument`, and it gives "no duplicate" when that reader
refuses the text. Its help says that the caller refuses such text by itself.
That is not true: `ConvertFrom-Json` reads text that `JsonDocument` refuses,
and it keeps the last value of the name.

Measured 2026-12-24 (PowerShell 7.5.4), with `Test-SfMergeAllowed`. The proof
gave `headCommit` and `factoryPaused` two times, first with a value that
must not merge. The guard refused the plain text. It gave `allow` for the
same text with one of these changes:

- a `/* x */` comment in the object, a `//` line before it, or a `//`
  comment after it;
- a comma after the last field;
- a field name in single quotes, or with no quotes;
- a value `NaN`;
- a value with 70 lists inside each other (`JsonDocument` stops at 64).

`Test-SfJsonDuplicateName` has two more callers with the same gap:

- `ConvertFrom-SfMergeProofSettingsFile` reads the settings file on `main`.
  A file that says `"gamingCheck": true`, and at its end
  `"gamingCheck": false /* x */`, was read with the gaming check off. With no
  comment the file is refused.
- `ConvertFrom-SfAppActionRequest` reads an action of the app. A body with
  the actions pause and resume and a comment was read as resume.

**What it can do today.** The coordinator and the merge command write the
proof with `ConvertTo-Json`, which cannot write such text. So no known path
gives the guard such a proof. The settings file is text that a pull request
can change, so there the gap can be reached: the file shows one value, and
the factory uses another.

## What it must prove

- `Test-SfMergeAllowed` refuses each text of the list above with the check
  `proof`. Each one is a case with `raw` in
  `tests/fixtures/guard-attacks/attacks.json`.
- Text that the duplicate check cannot read is Not known, never "no
  duplicate" (CLAUDE.md hard rule 13).
- The settings file reader and the app action reader refuse the same texts.
- Mutation checks: each new refusal is removed, and a test fails.
- A change to a refusal of the guard needs the owner's branch scan (AGENTS.md
  section 5).
