# SF-RISKY-GLOB-1: a risky-path pattern with `!` or `{a,b}` is read as plain text, so it protects nothing

**OPEN.** Filed 2026-11-30 by SF-ROUTE-1 (second re-review). Kind: code.

> **Open board** | Stage 1: pieces | 18 | **SF-RISKY-GLOB-1** | **A risky-path pattern with `!` or a brace list protects nothing, and the settings file accepts it** |

## What is wrong

The settings reader (`Read-SfTargetSettings`) accepts risky-path patterns such
as `!infra/**` and `src/{a,b}/k.ps1`. The glob (`ConvertFrom-SfPathGlob`)
reads `!`, `{`, `}` and `,` as plain characters. So:

- `src/{a,b}/k.ps1` matches no real path; `src/a/k.ps1` is not risky.
- `!infra/**` matches no real path; it neither adds nor removes a path.

The guard and routing agree with each other, so neither is weaker than the
other. But an owner who writes a negation or a brace list in the settings
file gets no protection for those paths, and nothing tells the owner.

## What it must prove

- A design decision first (design section 7): refuse these characters in a
  risky-path pattern, or support brace lists. The safe choice is to refuse.
- A test: the settings reader refuses a pattern with `!`, `{`, `}` or `,`,
  with an owner sentence that names the pattern.
- A test: the sample settings still load.
- A mutation of each refused character.
