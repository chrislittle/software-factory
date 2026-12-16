# SF-GUARD-ATTACK-TESTS-RAW-1: the attack list has no case that only the text of the proof can show

**OPEN.** Filed 2026-12-16 by SF-GUARD-ATTACK-TESTS-1. Kind: tests.

> **Open board** | Stage 1: pieces | 29 | **SF-GUARD-ATTACK-TESTS-RAW-1** | **The attack list cannot hold a proof with a field name two times, a proof that is not an object, or an error in the guard** |

## What it is

SF-GUARD-ATTACK-TESTS-1 made the fixed list of bad merges
(`tests/fixtures/guard-attacks/attacks.json`). Each case changes a passing
proof with set, remove and append edits on its fields. Three refusals of the
guard cannot be reached that way:

- **A field name two times in one object.** `Test-SfMergeAllowed` refuses it
  before the guard reads the proof. An edit on a hashtable cannot make a
  duplicate name: only the JSON text can.
- **A proof that is not an object** (a list, a number, null). The guard
  refuses it as Not known. The edits start from an object.
- **The catch-all.** The guard refuses as Not known when a check throws an
  error that nothing foresaw. No proof data reaches it today:
  `tests/unit/Guard.Tests.ps1` reaches it with a mock. In the mutation run of
  SF-GUARD-ATTACK-TESTS-1, the removal of that refusal was not caught by the
  attack list.

`tests/unit/Guard.Tests.ps1` tests all three, beside the code.

## What it must prove

- The attack list can hold a case as raw proof text, and the test sends that
  text to `Test-SfMergeAllowed` unchanged.
- A case with a field name two times is refused with the check `proof`.
- A case whose proof is a JSON list is refused with the check `proof`.
- The catch-all has an attack case, or the item records why no data can reach
  it and what test holds it instead.
- Mutation checks: remove each of the three refusals, and an attack case
  fails.
