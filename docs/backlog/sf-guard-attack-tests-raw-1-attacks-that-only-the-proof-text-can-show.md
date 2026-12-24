# SF-GUARD-ATTACK-TESTS-RAW-1: the attack list has no case that only the text of the proof can show

**DONE 2026-12-24.** PR: fix/sf-guard-attack-tests-raw-1-attacks-as-proof-text. Filed 2026-12-16 by SF-GUARD-ATTACK-TESTS-1. Kind: tests.

> **Open board** | Closed since this list was last checked | 1 | **SF-GUARD-ATTACK-TESTS-RAW-1** | 2026-12-24. **The attack list holds whole proofs as text and one error in the guard, and the guard refuses each one** |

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

## Done (2026-12-24)

Tests only. No file under `src/` changed.

**What was built.** The attack list has 11 new cases, 80 in all.

- **Ten cases hold a whole proof as text** (`raw`, one item for each line).
  The test joins the lines with a line feed and sends the text unchanged.
  - Three proofs give one field name two times: in the proof, in the review,
    and in one changed file. Each proof has no other fault. The case has
    `onlyEntryPoint`: the test shows that `Get-SfGuardDecision` allows the
    proof that `ConvertFrom-Json` reads, and that `Test-SfMergeAllowed`
    refuses its text.
  - Seven proofs are not an object: a list that holds the passing proof, an
    empty list, a number, a JSON text, null, no text, and a proof that is cut
    off.
- **One case is an error in the guard** (`failsIn`). The test makes
  `Get-SfVersionFinding` throw with a Pester mock, on the passing proof.
- **A case can name the exact sentence of its refusal** (`text`). The three
  refusals have the same check and the same outcome. Without the sentence,
  the removal of the not-an-object refusal is not caught, because a later
  refusal takes its place.
- `docs/design.md` section 5 and `docs/architecture.md` say what the list
  holds. SF-GUARD-ATTACK-TESTS-LOCK-1 names the new fields.

**The catch-all: no proof data was found that reaches it.** One run by hand
put 24 hostile values in each place of the passing proof and of the allowed
variant: 7,056 proofs. None reached the catch-all, and `Test-SfMergeAllowed`
threw no error. That run is not a test in the repository. It does not show
that no data can ever reach it. The case with `failsIn` holds the refusal in
the attack list, and `tests/unit/Guard.Tests.ps1` holds it beside the code.

**Tests.** `tests/unit/GuardAttacks.Tests.ps1`: 99 tests, 15 of them new.
With the old helpers, 17 of the first 98 tests failed.

**Mutation checks: 19 applied, 19 caught.** Each one ran
`GuardAttacks.Tests.ps1`, and the file was put back.

- The three refusals: the duplicate name, the proof that is not an object,
  and the catch-all.
- The duplicate check does not read inner objects; it does not read lists.
- The entry point reads a list of one as its item.
- The test's own rules: the raw text is not used; the raw text is changed on
  its way; the error is not planted; the `text` rule is off; the two rules of
  `onlyEntryPoint` are off (two mutations).
- The list: a raw proof is out of step with `baseProof`; a case has edits and
  raw; a raw case has `from`; a raw case has no `text`.
- From the review: the `guard-error` case is removed; a raw case is removed;
  the raw text `5` is changed to `[]`, which another case holds.

**Found on the way.** The raw texts showed three gaps. In each one the guard
gives `allow` for a proof that it must refuse. This item does not change the
guard, so each gap is its own item, and its attack case comes with the fix:

- SF-GUARD-DUPLICATE-NAME-1: a comment, an extra comma or other loose JSON
  turns off the refusal of a field name given two times.
- SF-GUARD-FIELD-KEYS-1: a field with the name `Keys` turns off the refusal
  of an unknown field, and in the settings file it can turn off a check.
- SF-GUARD-COMMIT-LINE-FEED-1: a commit id with a line feed at its end
  passes.

**The independent review** said SHIP, with 0 to fix and 4 notes. Each note was
checked, and each one was right:

- No rule of SF-GUARD-ATTACK-TESTS-LOCK-1 held a change to what a case attacks
  with. That item now makes such a change wait, with its planted diffs.
- The `guard-error` case could be removed, and the suite passed. A new test
  holds the case, the number of raw cases, and that no two raw texts are the
  same.
- SF-GUARD-FIELD-KEYS-1 named four readers and said two. The two others were
  measured, and each has the gap. The item says so.
- SF-GUARD-COMMIT-LINE-FEED-1 said that two patterns were not measured. They
  were measured, and the item says what the guard answers.

The review-traps skill has three new kinds of defect from this item: two
parsers for one text, a dictionary member hidden by data, and `$` before a
line feed at the end.
