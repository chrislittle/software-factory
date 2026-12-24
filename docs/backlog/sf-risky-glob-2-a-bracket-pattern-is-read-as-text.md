# SF-RISKY-GLOB-2: a path pattern with `[ab]` is read as plain text, and the settings file accepts it

**OPEN.** Filed 2026-12-24 by SF-RISKY-GLOB-1. Kind: code.

> **Open board** | Stage 1: pieces | 42 | **SF-RISKY-GLOB-2** | **A path pattern with a list in square brackets matches only a path with that real name, and the settings file accepts it** |

## What is wrong

SF-RISKY-GLOB-1 refuses a path pattern with `!`, `{`, `}` or a comma. Other
pattern characters of other tools have the same defect:

- `[` and `]`: `src/[ab]/k.ps1` matches only a folder with the real name
  `[ab]`. `src/a/k.ps1` is not risky, and nothing tells the owner.
- `(`, `)` and `|`: `src/+(a|b)/k.ps1` and `src/@(a|b)/k.ps1` match only
  folders with those real names.

The glob (`ConvertFrom-SfPathGlob`) reads each of them as plain text.
Routing (`Test-SfRouteEntryRisky`) stops the literal head at `[`, so routing
is stricter, never weaker. The guard is the part that does not protect.

These characters are not the same case as the four that are refused. A real
path can hold them: `src/app[1]/x.js` is a test case of the guard today
(`tests/unit/Guard.Tests.ps1`, "a pattern with brackets means the brackets").
A refusal changes that rule. The owner can write `?` in the place of the
character. A pattern for a folder must then end with `/**`: `app[1]` covers
every path under it, `app?1?` does not, and `app?1?/**` does (the hint in
`Read-SfSettingsObject`).

## What it must prove

- A design decision first (design sections 7 and 9), by the owner: refuse
  `[`, `]`, `(`, `)` and `|`, or keep them as plain text and say so where the
  owner writes a pattern.
- If they are refused: a test of each character through the reader and the
  schema, the next schema version (hard rule 1), and a mutation of each one.
  The list is `$globRefused` in `Get-SfTargetSettingsField`.
- If they stay: a test that the text about path patterns says what `[` means.
- The two guard cases with brackets follow the decision.
