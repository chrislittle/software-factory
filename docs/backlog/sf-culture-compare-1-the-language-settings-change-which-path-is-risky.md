# SF-CULTURE-COMPARE-1: with the Turkish language settings, a risky path in capitals is not read as risky

**OPEN.** Filed 2026-12-24 by SF-RISK-LABEL-CASE-1. Kind: code.

> **Open board** | Open work | 30 | **SF-CULTURE-COMPARE-1** | **With the Turkish language settings, INFRA/a.bicep is not on the risky path infra: the guard then asks for no security pass** |

## What is wrong

`Test-SfRiskyPath` ignores case with `RegexOptions.IgnoreCase` and no
`CultureInvariant`. That compare follows the language settings of the PC.
With `tr-TR`, the capital I and the small i are not one letter. Measured
2026-12-24, with the sample settings file:

| Path | en-US | tr-TR |
|---|---|---|
| `INFRA/a.bicep` | risky | not risky |
| `.GITHUB/x.yml` | risky | not risky |

`Test-SfRiskyPath` is the guard's classifier of risky paths. On a PC with
these settings, the guard asks for no security pass for such a path. A path
in small letters is read correctly.

`-like` and `-ilike` have the same defect: `COMPLEXITY:simple` does not match
`complexity:*` with `tr-TR` (measured). Then routing says that the job ticket
has no complexity label, and the intake step can write a second one.
The compare of a risk label is already right (SF-RISK-LABEL-CASE-1).

## What it must prove

- A Pester test runs `Test-SfRiskyPath` with `tr-TR` and `en-US` on the two
  paths above. The answers are the same.
- The scope and complexity readers give the same answer in both settings.
- Each other compare that ignores case is listed, with a decision: the other
  parts of routing (`Test-SfRouteEntryRisky`), the guard and the bootstrap.
- A mutation check for each compare that changes.
- The change touches the guard's classifier. So the security pass reads it,
  and the owner runs a branch scan (AGENTS.md section 5).
