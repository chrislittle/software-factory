# SF-WEAK-TEST-CHECK-1: a builder can delete a test assertion or make it weaker, and CI result still passes

**OPEN.** Filed 2026-12-03 by SF-LOOPS-DESIGN-1. Kind: design, schema and code. Waits for the scope freeze to end (design section 14.10).

> **Open board** | Open work | 107 | **SF-WEAK-TEST-CHECK-1** | **A pull request that deletes a test assertion or makes one weaker can merge, because a weaker test still passes** |

## What is wrong

Design section 3b, Why the factory has loops and The seam. The source that
section names found more than 100 test assertions that agents made weaker.
A weaker test passes, so `CI result` cannot see it. In the factory the
reviewer may see it or not, and no person reads the change (design section
12, decided 2026-12-03).

AGENTS.md section 5 has the rule for this repository's own agents: "Never
weaken it until it passes." A target has no check of that rule.

## What to build

- A check that reads the changed test files of a pull request and finds: a
  deleted test, a deleted assertion, a test marked to skip, and an
  assertion made weaker by a known shape (an exact value changed to a
  range, to "not null" or to "any").
- What a test file is, and what an assertion looks like, comes from the
  target's settings file, because each target has its own test tools.
- The result is a record for the exact head commit. The rule is fixed: a
  pull request with such a change is refused, or goes to a reviewer who
  must say that each change is correct, with the reason. The design item
  chooses one, and the status comment says the rule in plain words.
- A change that the check cannot classify is Not known, and goes to the
  reviewer. It is never read as "no test was weakened".

## To decide in the design first

- Refuse, or send to review. The recommendation: send to review, with the
  reviewer's answer as proof that the guard reads, because some test
  changes are correct (AGENTS.md section 5: a behaviour changed on
  purpose).
- What runs the check, so that the builder's branch cannot change it
  (SF-FAIL-BEFORE-PASS-AFTER-1 has the same question).

## What it must prove

- The design change in `docs/design.md` section 5 first: the rule, the
  proof, and the guard refusal with its row.
- The schema changes (`target-settings`, `merge-proof`, `guard-decision`),
  each with a `schemaVersion` bump, a sample, an entry in
  `docs/schema-changes.md` and a contract test.
- A test for each shape with a planted example: a deleted assertion, a
  deleted test, a skipped test, an exact value made a range. Each is found.
- A test that a pull request which only adds assertions, or changes no
  test file, gives "nothing weakened", from the files it read and not from
  an exit code.
- A guard test and a mutation for each refusal: a record for an older head
  commit, a weakened test with no reviewer answer, and Not known.
- One run in `factory-sandbox`: a branch that deletes one assertion does
  not merge without the reviewer's answer.
