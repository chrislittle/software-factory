# SF-GATES-3: three gates skip a file whose name has a letter outside ASCII

**OPEN.** Filed 2026-12-24 by SF-GATES-2. Kind: code, tests only. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 147 | **SF-GATES-3** | **Three gates skip a file whose name has a letter outside ASCII, and say nothing** |

## What it is

`git ls-files` writes a file name with a letter outside ASCII as escapes in
quotes. A gate that then asks `Test-Path` for that name finds no file, and it
drops the file with no word. SF-GATES-2 measured this on 2026-12-24 with git
2.43.0, and fixed it in `tests/unit/SourceHygiene.Tests.ps1` with
`-c core.quotePath=false`.

Three more gates read their files in the same way:

- `tests/unit/NoLiveIdentifiers.Tests.ps1`;
- `tests/unit/FactoryWords.Tests.ps1`;
- `tests/unit/ProductNames.Tests.ps1`.

No file of the repository has such a name today.

## What it must prove

- A planted file with such a name, with a text that the gate refuses, fails
  each of the three gates (a test and a mutation check for each).
