# SF-SOURCE-HYGIENE-LINE-BREAKS-1: the source hygiene gate does not find a Unicode line break in a source file

**OPEN.** Filed 2026-12-04 by SF-DONE-MEANS-1 (review round 1, note 4). Kind: code (a gate). Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 115 | **SF-SOURCE-HYGIENE-LINE-BREAKS-1** | **A source file can hold a Unicode line break that no person sees, and no gate finds it** |

## What it is

`tests/unit/SourceHygiene.Tests.ps1` fails on a control character (CLAUDE.md
hard rule 15). It does not look for the two Unicode line breaks, U+2028 (line
separator) and U+2029 (paragraph separator). They are not control
characters, and an editor shows nothing for them.

SF-DONE-MEANS-1 had both characters in a regular expression of
`src/SoftwareFactory/Private/steps/DoneMeans.ps1`. The author wrote an
escape for each one. A file tool wrote the character in place of the escape.
The independent review found it. The same thing happened one more time in
the fix round, in a scratch file.

## What to do

- The gate fails on U+2028 and U+2029 in each file that it reads.
- Look for other characters of the same kind (for example a zero-width
  space, U+200B) and decide for each one.
- The powershell-traps skill says how to write such a character: as an
  escape of the .NET regular expression, built from parts, or as
  `[char]0x2028`.

## What it must prove

- A test plants each character in a temporary file, and the gate names the
  file and the character.
- A mutation that removes one character from the gate makes that test fail.
- The gate passes on the repository as it is.
