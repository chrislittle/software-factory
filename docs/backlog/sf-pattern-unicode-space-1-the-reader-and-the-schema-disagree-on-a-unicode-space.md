# SF-PATTERN-UNICODE-SPACE-1: the reader and the schema disagree on a Unicode space at an end of a path pattern

**OPEN.** Filed 2026-12-24 by SF-RISKY-GLOB-1 (review). Kind: code and schema.

> **Open board** | Open work | 60 | **SF-PATTERN-UNICODE-SPACE-1** | **The settings schema accepts a path pattern with a Unicode space at an end, and the settings reader refuses it** |

## What is wrong

The reader (`Get-SfTargetSettingsField`) and the schema (`$defs.globs`) both
refuse a path pattern with a space at the start or at the end. Both write the
rule as `\s`, and the two do not give `\s` the same meaning.

Measured on 2026-12-24 with PowerShell 7.5.4 (`-cmatch` and `Test-Json`): the
reader refuses U+0085, U+00A0, U+1680, U+2003, U+2028, U+2029, U+202F and
U+3000 at each end, and the schema accepts them. Both refuse U+0020. Both
accept U+FEFF, which a person cannot see either.

The reader is the stricter one, so the guard is not weaker. But a tool that
checks a settings file with the schema alone gives a different answer. The
test of SF-RISKY-GLOB-1 that compares the two rules reads the characters 32
to 126 only.

## What it must prove

- One answer of the reader and of the schema for each of these characters at
  the start, at the end and inside a pattern.
- The character class in both rules is written out, not `\s`.
- A decision for U+FEFF: refuse it at an end, or say why not.
- The next schema version, if a pattern that the schema takes today is
  refused (hard rule 1).
- A mutation of the class in the reader, and one in the schema.
